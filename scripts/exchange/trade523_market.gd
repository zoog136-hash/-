extends RefCounted
## Offline 523 서버 거래소 (the original Trade window's data and rules).
## - 검색 분류: the original UITradeMarketCategory tree (DescData_Korean names)
##   and UITradeMarketCategoryMappingView (ItemClass -> category).
## - 구매: locally restocked offers for the installed TWILIGHT catalog.
##   The original 스킬카드 category lists each card separately. Captured unit
##   prices inform local estimates and the stock restocks daily.
## - 기존 매물: no new listings. Previously saved escrow can be cancelled,
##   recovered after expiry or settled using its original recorded sale time.
## - 축복받은 주문서: the scrolls the original lists by bless state
##   (UITradeMarketAttrItemsByBless) are also sold blessed (bless 2) at a
##   fixed 100 다이아 per scroll, in 1/10/100 lots from a large daily stock.
## All transfers use game currency and one atomic save, never a server.
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const Frozen=preload("res://scripts/exchange/frozen_exchange.gd")
const FrozenCatalog=preload("res://scripts/exchange/frozen_catalog.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")
const DUMMY=preload("res://scripts/quests/source_dummy523.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const REFERENCE_UNITS_PATH: String="res://data/exchange/frozen_reference_units.json"
const REFERENCE_UNITS_SHA256: String="82f5c2f4528a4a8ef1ef3007249920d1265a8c0b8d4aee59b917a369b5bfc3c3"
const STATE_KEY: String="trade523"
const DIAMOND: String="다이아"
## ItemTradeMarketPolicyValue (ServiceRegionCode KR).
const MIN_SALE_AMOUNT: int=10
const MAX_SALE_AMOUNT: int=9999999
## Previous TWILIGHT tax remains only for unsettled legacy sales.
const TAX_PERCENT: int=7
const BASE_TAX_PERCENT: int=2
const CASTLE_TAX_PERCENT: int=5
const HERO_GRADE: int=4
const HIGH_GRADE_MULTIPLIERS: Dictionary={32:10,52:100}
const DEFAULT_ESTIMATED_UNIT: Dictionary={1:0.1,2:1.0,3:10.0,4:500.0,5:5000.0}
const STACKABLE_LOT_SIZE: int=100
const SKILL_CARD_CATEGORY: int=31
## Blessed scroll offers (original bless-distinguished trade items).
const BLESS_TABLE: String="UITradeMarketAttrItemsByBless"
const BLESSED_CODE: int=2
const BLESSED_UNIT_PRICE: int=100
const BLESSED_DAILY_UNITS: int=10000
const BLESSED_LOTS: Array[int]=[1,10,100]
const BLESSED_PREFIX: String="축복받은 "
const BLESSED_BASIS: String="fixed_blessed"
## History rows kept (최근 한달, the original Trade_Tab_CalculateList message).
const HISTORY_DAYS: int=30
const LIMIT: int=9007199254740991
var world: Object
var _categories: Array=[]
var _names: Dictionary={}
var _mapping: Dictionary={}
var _by_category: Dictionary={}
var _exact_prices: Dictionary={}
var _peer_prices: Dictionary={}
var _prices_prepared: bool=false
var _top_categories: Dictionary={}
var _item_names: Dictionary={}
var _item_cache: Dictionary={}
var _blessed_ids: Dictionary={}
var problem: String=""

static func fresh_state() -> Dictionary:
	return {"version":1,"next_id":1,"listings":{},"history":[],"approx_day":0,"approx_used":{}}

static func _int(value: Variant, minimum: int=0, maximum: int=LIMIT) -> bool:
	return FrozenCatalog.integer(value,minimum,maximum)

static func validate_state(value: Variant) -> String:
	if not value is Dictionary or value.get("version")!=1:return "거래소 저장 형식 오류"
	if not _int(value.get("next_id"),1) or not _int(value.get("approx_day")) or not value.get("listings") is Dictionary or not value.get("history") is Array or not value.get("approx_used") is Dictionary:return "거래소 저장 항목 오류"
	for id: Variant in value.listings:
		var row: Variant=value.listings[id]
		if not id is String or not str(id).is_valid_int() or int(id)>=int(value.next_id) or not row is Dictionary:return "거래소 판매 번호 오류"
		for key: String in ["item_class_id","quantity","price","registered_at","expires_at","sell_at"]:
			if not _int(row.get(key),-1):return "거래소 판매 수치 오류"
		if int(row.quantity)<1 or int(row.price)<1 or not row.get("name") is String or not row.get("kind") in ["instance","native_stack","stack"]:return "거래소 판매 항목 오류"
		if row.kind=="instance" and (not row.get("instance") is Dictionary or not row.get("instance_id") is String):return "거래소 판매 장비 개체 오류"
	for entry: Variant in value.history:
		if not entry is Dictionary or not _int(entry.get("gross")) or not _int(entry.get("net")) or not _int(entry.get("at")):return "거래소 정산 내역 오류"
	for key: Variant in value.approx_used:
		if not key is String or not _int(value.approx_used[key],1):return "거래소 근사 매물 재고 오류"
	return ""

func configure(host: Object) -> Dictionary:
	world=host
	problem=""
	_item_cache.clear()
	_item_names.clear()
	_exact_prices.clear()
	_peer_prices.clear()
	_prices_prepared=false
	_load_categories()
	return {"ok":problem.is_empty(),"problem":problem}

func shop() -> Object:
	return world.get("source_shop") if world!=null else null

func _now() -> int:
	var owner: Object=shop()
	return int(owner._now()) if owner!=null else int(Time.get_unix_time_from_system())

## The read-only view is taken once per query. Mutating routes always stage a
## detached copy, and malformed persisted state cannot be silently replaced.
func _saved_trade() -> Variant:
	var owner: Object=shop()
	return owner.state.get(STATE_KEY,fresh_state()) if owner!=null else fresh_state()

func state_problem() -> String:
	var value: Variant=_saved_trade()
	var error: String=validate_state(value)
	if not error.is_empty():return error
	if int(value.approx_day)>_stock_day():return "거래소 재고 저장 시각이 현재보다 앞섭니다"
	return ""

func state() -> Dictionary:
	return (_saved_trade() as Dictionary).duplicate(true) if state_problem().is_empty() else {}

func _stock_day() -> int:
	var owner: Object=shop()
	return Frozen.day_at(maxi(_now(),int(owner.state.get("clock_highwater",0))) if owner!=null else _now())

func _stock_view() -> Variant:
	var value: Variant=_saved_trade()
	if not validate_state(value).is_empty():return null
	var day: int=_stock_day()
	if int(value.approx_day)>day:return null
	return value.approx_used if int(value.approx_day)==day else {}

## --- Catalog -----------------------------------------------------------------

func _desc(id: int) -> String:
	return str(SOURCE.row("DescData_Korean",id).get("Description",""))

func _load_categories() -> void:
	_categories.clear()
	_names.clear()
	_mapping.clear()
	_by_category.clear()
	_top_categories.clear()
	var rows: Array[Dictionary]=SOURCE.rows("UITradeMarketCategory")
	if rows.is_empty():
		problem="원본 거래소 분류 표(UITradeMarketCategory)가 필요합니다"
		return
	var children: Dictionary={}
	for row: Dictionary in rows:
		if not bool(row.get("IsEnable",false)):continue
		var id: int=int(row.ID)
		_names[id]=_desc(int(row.get("DescID",0)))
		var parent: int=int(row.get("ParentID",0))
		_top_categories[id]=id if parent==0 else parent
		if parent==0:_categories.append({"id":id,"name":_names[id],"children":[]})
		else:
			if not children.has(parent):children[parent]=[]
			children[parent].append({"id":id,"name":_names[id],"parent":parent})
	for top: Dictionary in _categories:
		top.children=children.get(int(top.id),[])
	var items: Variant=SOURCE.column("UITradeMarketCategoryMappingView","ItemClassID")
	var categories: Variant=SOURCE.column("UITradeMarketCategoryMappingView","UITradeMarketCategoryID")
	if items.size()==categories.size() and not items.is_empty():
		for index: int in items.size():_add_category_mapping(int(items[index]),int(categories[index]))
	else:
		for row: Dictionary in SOURCE.rows("UITradeMarketCategoryMappingView"):
			_add_category_mapping(int(row.get("ItemClassID",0)),int(row.get("UITradeMarketCategoryID",0)))
	# Build each category only after the final exact-ID mapping is selected.
	for item: int in _mapping:
		var category: int=_mapping[item]
		if not _by_category.has(category):_by_category[category]=[]
		_by_category[category].append(item)
	_blessed_ids.clear()
	for row: Dictionary in SOURCE.rows(BLESS_TABLE):
		var blessed: int=int(row.get("ItemId",0))
		if _mapping.has(blessed):_blessed_ids[blessed]=true

func _add_category_mapping(item: int, category: int) -> void:
	if item>0 and _names.has(category):_mapping[item]=category

func categories() -> Array:
	return _categories.duplicate(true)

func category_name(id: int) -> String:
	return str(_names.get(id,""))

func top_of(category: int) -> int:
	return int(_top_categories.get(category,0))

func category_of(item_class_id: int) -> int:
	return int(_mapping.get(item_class_id,0))

static func _median(values: Array) -> float:
	values.sort()
	var middle: int=values.size()/2
	return float(values[middle]) if values.size()%2==1 else (float(values[middle-1])+float(values[middle]))*0.5

## Only the normalized quote crosses the captured/local boundary. Ordinary,
## unenchanted, non-elemental diamond samples; never use raw captured stock.
static func captured_unit(row: Dictionary) -> float:
	if row.get("enchant")!=0 or row.get("element_level")!=0 or row.get("element")!="":return -1.0
	var attrs: Variant=row.get("attributes")
	if not attrs is Dictionary or attrs.get("blessed_type")!=1:return -1.0
	if row.get("currency_unit_id")!=34 or row.get("currency_class_id")!=2:return -1.0
	if not _int(row.get("bundle_price"),1) or not _int(row.get("bundle_size"),1):return -1.0
	return float(row.bundle_price)/float(row.bundle_size)

static func normalized_capture_units(rows: Array) -> Dictionary:
	var per_item: Dictionary={}
	for row: Dictionary in rows:
		var id: int=int(row.item_class_id)
		var unit: float=captured_unit(row)
		if unit<=0.0:continue
		if not per_item.has(id):per_item[id]=[]
		per_item[id].append(unit)
	for id: int in per_item:
		per_item[id]=_median(per_item[id])
	return per_item

## The compiled medians are valid only for the exact checked-in capture.
## A different capture still uses the full validator and normalizer.
static func _load_reference_units(snapshot_path: String=FrozenCatalog.PATH) -> Variant:
	var index := FileAccess.open(REFERENCE_UNITS_PATH,FileAccess.READ)
	if index==null or index.get_length()>64*1024:return null
	var raw: String=index.get_as_text()
	if raw.sha256_text()!=REFERENCE_UNITS_SHA256:return null
	var compiled: Variant=JSON.parse_string(raw)
	if not compiled is Dictionary or compiled.get("schema")!=1 or not compiled.get("units") is Dictionary:return null
	var snapshot := FileAccess.open(snapshot_path,FileAccess.READ)
	if snapshot==null or snapshot.get_length()!=compiled.get("snapshot_bytes"):return null
	if FileAccess.get_sha256(snapshot_path)!=compiled.get("snapshot_sha256"):return null
	var units: Dictionary={}
	for key: String in compiled.units:
		var id: int=int(key)
		var value: Variant=compiled.units[key]
		if str(id)!=key or not _int(id,1) or not value is String or value.length()!=16:return null
		var bytes: PackedByteArray=value.hex_decode()
		if bytes.size()!=8:return null
		var unit: float=bytes.decode_double(0)
		if not is_finite(unit) or unit<=0.0:return null
		units[id]=unit
	return units

func _index_reference_prices() -> void:
	var per_item: Variant=_load_reference_units()
	if per_item==null:
		var capture=FrozenCatalog.new()
		if not capture.load_snapshot() or not capture.captured():return
		per_item=normalized_capture_units(capture.rows())
	var peers: Dictionary={}
	for id: int in per_item:
		if not _mapping.has(id):continue
		var original: Dictionary=SOURCE.row("ItemClass",id)
		if original.get("TestItem")!=false or original.get("IsTradable")!=true or RETIRED_ITEMS.item(id):continue
		var unit: float=per_item[id]
		_exact_prices[id]=unit
		var grade: int=int(original.get("GradeID",0))
		var top: int=top_of(category_of(id))
		# One vote per base ItemClass, not one vote per repeatedly observed listing.
		for key: String in ["%d:%d"%[top,grade],"*:%d"%grade]:
			if not peers.has(key):peers[key]=[]
			peers[key].append(unit)
	for key: String in peers:_peer_prices[key]={"unit":_median(peers[key]),"peer_items":peers[key].size()}

func price_reference(item_class_id: int) -> Dictionary:
	return _price_reference(item_class_id, -1)

## A search result already carries the grade from its verified ItemClass.
## Other callers still resolve the original grade by ID on demand.
func _price_reference(item_class_id: int, grade: int) -> Dictionary:
	if not _mapping.has(item_class_id):return {}
	# Opening or reclaiming listings does not need normalized prices. Prepare
	# the offline quote index only when presenting a mapped item's price.
	if not _prices_prepared:
		_prices_prepared=true
		var started: int=FRAME_HITCH.now()
		_index_reference_prices()
		FRAME_HITCH.detail("market.price_index",started)
	if grade < 0:grade=int(SOURCE.row("ItemClass",item_class_id).get("GradeID",0))
	var top: int=top_of(category_of(item_class_id))
	if HIGH_GRADE_MULTIPLIERS.has(grade):
		var hero: Dictionary=_grade_price_reference(top,HERO_GRADE)
		var anchor: int=clampi(ceili(float(hero.unit)),MIN_SALE_AMOUNT,floori(MAX_SALE_AMOUNT/100.0))
		return {"unit":float(anchor*int(HIGH_GRADE_MULTIPLIERS[grade])),"basis":"hero_multiplier","hero_unit":anchor,"hero_basis":hero.basis}
	if _exact_prices.has(item_class_id):return {"unit":float(_exact_prices[item_class_id]),"basis":"observed_estimate"}
	return _grade_price_reference(top,grade)

func _grade_price_reference(top: int, grade: int) -> Dictionary:
	var key: String="%d:%d"%[top,grade]
	if _peer_prices.has(key):return {"unit":float(_peer_prices[key].unit),"basis":"category_grade","peer_items":int(_peer_prices[key].peer_items)}
	key="*:%d"%grade
	if _peer_prices.has(key):return {"unit":float(_peer_prices[key].unit),"basis":"grade","peer_items":int(_peer_prices[key].peer_items)}
	return {"unit":float(DEFAULT_ESTIMATED_UNIT.get(grade,0.1)),"basis":"local_default"}

func reference_unit_price(item_class_id: int) -> float:
	return float(price_reference(item_class_id).get("unit",0.0))

static func _source_key(id: int) -> String:
	return "m523:item:"+str(id)

func _local_record(id: int) -> Dictionary:
	return world._catalog_item_from_source_id(_source_key(id)) if world!=null and world.has_method("_catalog_item_from_source_id") else {}

## Never advertise a source-table-only item the live supply owner cannot grant.
## The full original definition (record) is read on demand from the
## definitions' own bounded LRU (D.definition_id); the market keeps only the
## verdict and what a row needs (_item_summary).
func item(item_class_id: int) -> Dictionary:
	var summary: Dictionary=_item_summary(item_class_id)
	if summary.is_empty():return {}
	var record: Dictionary=_item_record(item_class_id)
	if record.is_empty():return {}
	return {"item_class_id":item_class_id,"name":str(summary.name),"record":record,"grade":int(summary.grade),"max_stack":int(summary.max_stack)}

## The checked original definition of a grantable item, {} when the live
## catalog entry no longer matches it (the same identity check item() made).
func _item_record(item_class_id: int) -> Dictionary:
	var catalog: Dictionary=_local_record(item_class_id)
	if catalog.is_empty():return {}
	var record: Dictionary=D.definition_id(str(item_class_id)).get("native_record",{})
	return record if D.matches(catalog,record) else {}

## {item_class_id, name, grade, max_stack, deadline} of a grantable item, {}
## otherwise; one verdict per item and live catalog entry. `deadline` is
## has_deadline(record): without it D.deadline_problem never depends on the
## clock, so a search needs no definition for that item. Browsing every
## category kept 1,442 whole definitions here (+37 MB, 523.1380).
func _item_summary(item_class_id: int) -> Dictionary:
	if not _mapping.has(item_class_id) or RETIRED_ITEMS.item(item_class_id):return {}
	var catalog: Dictionary=_local_record(item_class_id)
	if catalog.is_empty():return {}
	var cached: Variant=_item_cache.get(item_class_id)
	if cached is Dictionary and is_same(cached.catalog,catalog):return cached.item
	var found: Dictionary=_grant_summary(item_class_id,catalog,false)
	_item_cache[item_class_id]={"catalog":catalog,"item":found}
	return found

## The index only needs the registered DTO. Read one detached row from the
## verified registration file without evicting combat items from either LRU.
## Generic stores, missing templates and mismatches take the live path.
static func _index_record(id: int, catalog: Dictionary, original: Dictionary) -> Dictionary:
	var store: Object = FIELDS._store
	if not FIELDS.lazy(catalog) or store == null or store.get_script() != D.CURRENT_DTO.TemplateStore: return {}
	if store.interning or store.file == null or not store.file.is_open(): return {}
	var row: Variant = store.record(str(id))
	if not row is Dictionary or row.get("source_item_class_id") != id or row.get("sourceId") != _source_key(id): return {}
	if row.get("source_projection") != "current523_original_typed_game_dto_v1" or row.get("source_original_item") != original: return {}
	if row.get("source_definition_archive") != SOURCE.identity() or not D.matches(catalog,row): return {}
	return row

func _grant_summary(id: int, catalog: Dictionary, building: bool) -> Dictionary:
	var original: Dictionary=SOURCE.row("ItemClass",id)
	if original.get("TestItem")!=false or original.get("IsTradable")!=true or not DUMMY.item_id_evidence(id).is_empty():return {}
	var record: Dictionary=_index_record(id,catalog,original) if building else {}
	var from_template: bool=not record.is_empty()
	if not from_template:record=D.definition_id(str(id)).get("native_record",{})
	if not D.matches(catalog,record) or not _ordinary(record) or not INV.coin_wallet(id).is_empty() or not D.currency_identity_name(record).is_empty():return {}
	var equipment: bool=D.equipment(record)
	if not equipment:
		# A non-empty registered DTO is only produced for a non-excluded,
		# verified source definition. Storage is the last supply fallback:
		# a positive answer suffices for this boolean, never for a grant.
		var storage: bool=from_template and STACK._storage_candidate(record) and STACK._storage_row_allowed(record,original)
		if not storage and STACK.supply_profile(record).is_empty():return {}
	var summary: Dictionary={"item_class_id":id,"name":_item_name(id),"grade":int(original.GradeID),"max_stack":1 if equipment else maxi(1,int(original.MaxStackAmount)),"deadline":has_deadline(record)}
	if building:summary["grant"]=_grant_identity(record)
	return summary

func _source_clock_offset() -> int:
	return int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)) if world!=null else 540

func _ordinary(record: Dictionary) -> bool:
	return record.get("source_m_native_item")==true and int(record.get("source_bless_raw",1))==1 and str(record.get("bless_state","normal")) in ["","normal"] and not bool(record.get("is_engraved",false))

func _item_name(id: int) -> String:
	if not _item_names.has(id):
		var row: Dictionary=SOURCE.row("ItemClass",id)
		var title: String=_desc(int(row.get("DescID",0)))
		if not title.is_empty():_item_names[id]=title
	return str(_item_names.get(id,""))

## Only the title is needed to reject most rows in a text search without
## the prepared index. Use the same unique source IDs as _item_name(),
## without unpacking every field of each non-matching ItemClass.
func _search_item_name(id: int, desc_ids: Variant) -> String:
	if _item_names.has(id):return str(_item_names[id])
	var positions: PackedInt32Array=SOURCE.related_indices("ItemClass","ID",id)
	if positions.size()!=1 or positions[0]>=desc_ids.size():return _item_name(id)
	var title: String=_desc(int(desc_ids[positions[0]]))
	if not title.is_empty():_item_names[id]=title
	return title

## The equipment ceiling is one. Stackable listings use one 100-unit lot
## within the item's original stack ceiling and the existing sale limits.
static func local_lot(max_stack: int, unit: float) -> Dictionary:
	if max_stack<1 or not is_finite(unit) or unit<=0.0:return {}
	var size: int=mini(max_stack,STACKABLE_LOT_SIZE)
	var total: float=minf(unit*float(size),float(MAX_SALE_AMOUNT))
	return {"size":size,"price":maxi(MIN_SALE_AMOUNT,ceili(total))}

func _single_card_offers(item_class_id: int) -> bool:
	return top_of(int(_mapping.get(item_class_id,0)))==SKILL_CARD_CATEGORY

static func _listing_key(item_class_id: int, ordinal: int=0) -> String:
	return "local:%d:%d" % [item_class_id,ordinal] if ordinal>0 else "local:%d" % item_class_id

static func _listing_parts(key: String) -> PackedInt64Array:
	if not key.begins_with("local:"):return []
	var parts: PackedStringArray=key.trim_prefix("local:").split(":",true,2)
	if parts.size()>2:return []
	var numbers:=PackedInt64Array()
	for part: String in parts:
		if not part.is_valid_int() or int(part)<=0 or str(int(part))!=part:return []
		numbers.append(int(part))
	return numbers

static func _daily_units(info: Dictionary) -> int:
	return mini(int(info.max_stack),STACKABLE_LOT_SIZE)

func _live_item(item_class_id: int) -> Dictionary:
	var info: Dictionary=item(item_class_id)
	if info.is_empty() or not D.deadline_problem(info.record,_source_clock_offset()).is_empty():return {}
	return info

## search()'s live item: its cached verdict for this catalog entry when there
## is one (_live_summary: no definition read unless a clock-dependent field
## needs the deadline check), else the full item() check as before.
func _live_search_item(item_class_id: int) -> Dictionary:
	var cached: Variant=_item_cache.get(item_class_id)
	if cached is Dictionary and is_same(cached.catalog,_local_record(item_class_id)):return _live_summary(item_class_id)
	return _live_item(item_class_id)

## _live_item() without the definition when the row fields suffice: an item
## with no clock-dependent field needs no deadline check (has_deadline()).
func _live_summary(item_class_id: int) -> Dictionary:
	var summary: Dictionary=_item_summary(item_class_id)
	if summary.is_empty():return {}
	if not bool(summary.deadline):return summary
	var record: Dictionary=_item_record(item_class_id)
	if record.is_empty() or not D.deadline_problem(record,_source_clock_offset()).is_empty():return {}
	return summary

func _price_listing(item_class_id: int, key: String, info: Dictionary, ref: Dictionary, single: bool) -> Dictionary:
	var lot: Dictionary=local_lot(1 if single else int(info.max_stack),float(ref.unit))
	if lot.is_empty():return {}
	var paid_unit: float=float(lot.price)/float(lot.size)
	return {"key":key,"name":str(info.name),"item_class_id":item_class_id,"bundle_size":int(lot.size),"bundle_price":int(lot.price),"unit_price":paid_unit,"unit_price_display":maxi(1,ceili(paid_unit)),"available":1,"enchant":0,"approx":true,"price_basis":str(ref.basis),"grade":int(info.grade),"local":true}

## Static search index (build stage / Loading): for every mapped item that
## the live catalog can grant, [name, grade, max_stack, has_deadline] - what
## item() and _item_name() give, without projecting the item's definition on
## each search (a whole-market search projected every mapped item: 4.4 s on the
## phone). A pure function of the verified originals, the catalog's mapped
## items, this code and the engine. Read from the startup bake (a private build
## seed ships it). A public cache miss uses the requested search. Items with
## a deadline still check it against the clock per search.
const INDEX_BAKE: String="trade523_market_index"
const INDEX_SCHEMA: String="twilight.trade523.market-index.v2"
const INDEX_CODE: Array[String]=[
	"res://scripts/exchange/trade523_market.gd","res://scripts/loot/patch523_monster_drops.gd",
	"res://scripts/loot/current523_native_fields.gd","res://scripts/loot/current523_native_item_projection.gd",
	"res://scripts/loot/current523_native_stack.gd","res://scripts/loot/patch523_item_inventory.gd",
	"res://scripts/quests/source_dummy523.gd","res://scripts/loot/retired_enhancement_items523.gd",
	"res://scripts/resources/current523_definition_rows.gd",
]
const BAKE=preload("res://scripts/resources/current523_bake_cache.gd")
static var _index: Dictionary={}
static var _index_generation: int=-1
static var _index_key: String=""
static var _index_pending: Array=[]
static var _index_building: Dictionary={}
static var _index_market: Variant=null

static func index_ready() -> bool:
	return _index_generation==SOURCE.cache_generation()

static func _prepared_index_key() -> String:
	return BAKE.key([INDEX_SCHEMA,SOURCE.verified_key(),BAKE.code_key(INDEX_CODE),BAKE.engine_key()])

## Prepared entries carry the original identity checked by D.matches().
## A removed or changed local grant falls back to the live item check.
static func _grant_identity(record: Dictionary) -> Dictionary:
	var identity: Dictionary={}
	for key: String in ["name","source","sourceId","sourceUrl","slot","type","grade"]:
		identity[key]=str(record.get(key,""))
	return identity

static func load_prepared_index() -> bool:
	if index_ready():return true
	var cached: Variant=BAKE.read(INDEX_BAKE,_prepared_index_key())
	if not cached is Dictionary or cached.get("schema")!=INDEX_SCHEMA or not cached.get("items") is Dictionary:return false
	_index=cached.items
	_index_generation=SOURCE.cache_generation()
	return true

## The private startup build calls this, and the device itself in small
## slices after Loading when no prepared index matches (runtime_index_repair).
## Until then the game evaluates the requested search against its live catalog.
static func build_index_step(host: Object, budget_usec: int) -> bool:
	if index_ready():return true
	if _index_key.is_empty():
		if host==null or not host.has_method("_catalog_item_from_source_id"):return true
		var key: String=_prepared_index_key()
		if key.is_empty():return true
		var market=load("res://scripts/exchange/trade523_market.gd").new()
		if not market.configure(host).ok:return true
		_index_key=key
		_index_market=market
		_index_pending=market._mapping.keys()
		_index_building={}
	var started: int=Time.get_ticks_usec()
	while not _index_pending.is_empty() and Time.get_ticks_usec()-started<budget_usec:
		var id: int=int(_index_pending.pop_back())
		if RETIRED_ITEMS.item(id):continue
		var catalog: Dictionary=_index_market._local_record(id)
		if catalog.is_empty():continue
		var info: Dictionary=_index_market._grant_summary(id,catalog,true)
		if info.is_empty() or str(info.name).is_empty():continue
		_index_building[id]=[info.name,int(info.grade),int(info.max_stack),info.deadline,info.grant]
	if not _index_pending.is_empty():return false
	_index=_index_building
	_index_building={}
	_index_market=null
	var stored: bool=BAKE.write(INDEX_BAKE,_index_key,{"schema":INDEX_SCHEMA,"items":_index})
	_index_key=""
	if stored:_index_generation=SOURCE.cache_generation()
	return true

## Whether D.deadline_problem can depend on the clock for this record.
static func has_deadline(record: Dictionary) -> bool:
	if record.get("source_delete_time_unresolved",false):return true
	for key: String in ["source_start_time_raw","source_end_time_raw","source_delete_time_raw"]:
		if FIELDS.has_field(record,key):return true
	return false

## Name lookup before deal construction. Take a single live stock projection.
func search(category: int, query: String="") -> Array:
	var used: Variant=_stock_view()
	if not used is Dictionary:return []
	var ids: Array=[]
	if category==0:ids=_mapping.keys()
	else:
		ids=_by_category.get(category,[]).duplicate()
		for top: Dictionary in _categories:
			if int(top.id)!=category:continue
			for child: Dictionary in top.children:ids.append_array(_by_category.get(int(child.id),[]))
			break
	var needle: String=query.strip_edges().replace(" ","")
	var started: int=FRAME_HITCH.now()
	var found: Array=[]
	var indexed: bool=index_ready()
	var desc_ids: Variant=SOURCE.column("ItemClass","DescID") if not indexed and not needle.is_empty() else []
	if not (desc_ids is Array or desc_ids is PackedFloat64Array or desc_ids is PackedInt64Array or desc_ids is PackedInt32Array):desc_ids=[]
	# Group today's spent single offers once for the category summary.
	var spent_by_item: Dictionary={}
	for key: String in used:
		var parts: PackedInt64Array=_listing_parts(key)
		if parts.size()!=2:continue
		if not spent_by_item.has(parts[0]):spent_by_item[parts[0]]=[]
		spent_by_item[parts[0]].append(parts[1])
	for id: int in ids:
		var info: Dictionary={}
		var name: String=""
		var catalog: Dictionary=_local_record(id)
		if catalog.is_empty():continue
		var entry: Variant=_index.get(id) if indexed else null
		if entry is Array and entry.size()==5 and entry[4] is Dictionary and D.matches(catalog,entry[4]):
			name=str(entry[0])
			if not needle.is_empty() and not name.replace(" ","").contains(needle):continue
			if bool(entry[3]):
				info=_live_search_item(id)
				if info.is_empty():continue
			else:info={"name":name,"grade":int(entry[1]),"max_stack":int(entry[2])}
		else:
			name=_search_item_name(id,desc_ids) if not desc_ids.is_empty() else _item_name(id)
			if name.is_empty() or (not needle.is_empty() and not name.replace(" ","").contains(needle)):continue
			info=_live_search_item(id)
			if info.is_empty():continue
		var reference: Dictionary=_price_reference(id,int(info.grade))
		var key: String=_listing_key(id)
		var count: int=0
		var row: Dictionary={}
		if not reference.is_empty() and not used.has(key):
			var single: bool=_single_card_offers(id)
			count=1
			if single:
				var units: int=_daily_units(info)
				count=units
				for ordinal: int in spent_by_item.get(id,[]):
					if ordinal<=units:count-=1
			if count>0:
				row=_price_listing(id,key,info,reference,single)
				if row.is_empty():count=0
		var basis: String=str(reference.get("basis",""))
		found.append({"item_class_id":id,"name":name,"min_price":int(row.get("unit_price_display",0)),"unit_price":float(row.get("unit_price",0.0)),"count":count,"approx":not basis.is_empty(),"grade":int(info.grade),"local":true,"price_basis":basis})
	# Blessed scrolls: a separate summary row under the same original category.
	for id: int in _blessed_ids:
		if not ids.has(id):continue
		var blessed: Dictionary=blessed_item(id)
		if blessed.is_empty() or (not needle.is_empty() and not str(blessed.name).replace(" ","").contains(needle)):continue
		var offers: int=_blessed_rows(id,used,blessed).size()
		found.append({"item_class_id":id,"bless_raw":BLESSED_CODE,"name":str(blessed.name),"min_price":BLESSED_UNIT_PRICE if offers>0 else 0,"unit_price":float(BLESSED_UNIT_PRICE) if offers>0 else 0.0,"count":offers,"approx":false,"grade":int(blessed.grade),"local":true,"price_basis":BLESSED_BASIS})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.grade)>int(b.grade) if int(a.grade)!=int(b.grade) else (str(a.name)<str(b.name) if str(a.name)!=str(b.name) else int(a.item_class_id)<int(b.item_class_id)))
	FRAME_HITCH.detail("market.search",started)
	return found

func listings(item_class_id: int) -> Array:
	var used: Variant=_stock_view()
	var base: String=_listing_key(item_class_id)
	# An already purchased pre-update lot used up this item's daily stock.
	if not used is Dictionary or used.has(base):return []
	var info: Dictionary=_live_summary(item_class_id)
	if info.is_empty():return []
	var ref: Dictionary=price_reference(item_class_id)
	if ref.is_empty():return []
	var single: bool=_single_card_offers(item_class_id)
	var offer: Dictionary=_price_listing(item_class_id,base,info,ref,single)
	if offer.is_empty():return []
	if not single:return [offer]
	var rows: Array=[]
	for ordinal: int in range(1,_daily_units(info)+1):
		var key: String=_listing_key(item_class_id,ordinal)
		if not used.has(key):rows.append(offer.merged({"key":key},true))
	return rows

func listing(key: String) -> Dictionary:
	if key.begins_with("bless:"):return _blessed_listing(key)
	var parts: PackedInt64Array=_listing_parts(key)
	if parts.is_empty():return {}
	var id: int=parts[0]
	var used: Variant=_stock_view()
	if not used is Dictionary or used.has(_listing_key(id)) or used.has(key):return {}
	var single: bool=_single_card_offers(id)
	if single!=(parts.size()==2):return {}
	var info: Dictionary=_live_summary(id)
	if info.is_empty() or (single and parts[1]>_daily_units(info)):return {}
	var ref: Dictionary=price_reference(id)
	return {} if ref.is_empty() else _price_listing(id,key,info,ref,single)

## --- Blessed scrolls -----------------------------------------------------------

## The blessed (bless 2) stack of an original bless-listed scroll, when the
## ordinary item itself can be granted here. {} otherwise.
func blessed_item(item_class_id: int) -> Dictionary:
	if not _blessed_ids.has(item_class_id):return {}
	var info: Dictionary=_live_item(item_class_id)
	if info.is_empty() or D.equipment(info.record) or not str(info.name).ends_with("주문서"):return {}
	var record: Dictionary=D.variant_item(info.record,BLESSED_CODE)
	if int(record.get("source_bless_raw",0))!=BLESSED_CODE or STACK.supply_profile(record).is_empty():return {}
	return {"item_class_id":item_class_id,"bless_raw":BLESSED_CODE,"name":BLESSED_PREFIX+str(info.name),"record":record,"grade":int(info.grade),"max_stack":int(info.max_stack)}

## Item class IDs offered blessed (the original bless-listed trade items).
func blessed_item_ids() -> Array:
	var found: Array=[]
	for id: int in _blessed_ids:
		if not blessed_item(id).is_empty():found.append(id)
	found.sort()
	return found

static func _blessed_stock_key(item_class_id: int, bless: int) -> String:
	return "bless:%d:%d" % [item_class_id,bless]

static func _blessed_key(item_class_id: int, bless: int, size: int) -> String:
	return "bless:%d:%d:%d" % [item_class_id,bless,size]

static func _blessed_parts(key: String) -> PackedInt64Array:
	if not key.begins_with("bless:"):return []
	var parts: PackedStringArray=key.trim_prefix("bless:").split(":")
	if parts.size()!=3:return []
	var numbers:=PackedInt64Array()
	for part: String in parts:
		if not part.is_valid_int() or int(part)<=0 or str(int(part))!=part:return []
		numbers.append(int(part))
	return numbers

## Units of today's blessed stock still for sale.
static func _blessed_remaining(used: Dictionary, item_class_id: int, bless: int) -> int:
	return maxi(0,BLESSED_DAILY_UNITS-int(used.get(_blessed_stock_key(item_class_id,bless),0)))

func _blessed_rows(item_class_id: int, used: Variant, info: Dictionary) -> Array:
	if not used is Dictionary or info.is_empty():return []
	var remaining: int=_blessed_remaining(used,item_class_id,BLESSED_CODE)
	var rows: Array=[]
	for size: int in BLESSED_LOTS:
		if size>remaining or size>int(info.max_stack):continue
		rows.append({"key":_blessed_key(item_class_id,BLESSED_CODE,size),"stock_key":_blessed_stock_key(item_class_id,BLESSED_CODE),"name":str(info.name),"item_class_id":item_class_id,"bless_raw":BLESSED_CODE,
			"bundle_size":size,"bundle_price":size*BLESSED_UNIT_PRICE,"unit_price":float(BLESSED_UNIT_PRICE),"unit_price_display":BLESSED_UNIT_PRICE,"available":1,"enchant":0,
			"approx":false,"price_basis":BLESSED_BASIS,"grade":int(info.grade),"local":true,"remaining":remaining})
	return rows

## The blessed offers of one scroll (1 / 10 / 100 scrolls, 100 다이아 each).
func blessed_listings(item_class_id: int, bless: int=BLESSED_CODE) -> Array:
	if bless!=BLESSED_CODE:return []
	return _blessed_rows(item_class_id,_stock_view(),blessed_item(item_class_id))

func _blessed_listing(key: String) -> Dictionary:
	var parts: PackedInt64Array=_blessed_parts(key)
	if parts.is_empty() or int(parts[1])!=BLESSED_CODE:return {}
	for row: Dictionary in blessed_listings(int(parts[0]),int(parts[1])):
		if str(row.key)==key:return row
	return {}

func diamonds() -> int:
	return int(world.inventory.get(DIAMOND,0)) if world!=null else 0

## --- Purchase ----------------------------------------------------------------

func quote_buy(key: String) -> Dictionary:
	var blocked: String=state_problem()
	if not blocked.is_empty():return _fail(blocked+" · 기존 저장 보존")
	var row: Dictionary=listing(key)
	if row.is_empty():return _fail("판매 중인 TWILIGHT 매물이 없습니다")
	if diamonds()<int(row.bundle_price):return _fail("다이아가 부족합니다")
	return {"ok":true,"row":row,"total":int(row.bundle_price),"balance":diamonds()}

func buy(key: String) -> Dictionary:
	var phase: int=FRAME_HITCH.now()
	var quoted: Dictionary=quote_buy(key)
	if not quoted.ok:return quoted
	var owner: Object=shop()
	phase=FRAME_HITCH.detail_next("trade.quote",phase)
	var started: Dictionary=owner._start()
	phase=FRAME_HITCH.detail_next("trade.start",phase)
	if not started.get("ok",false):return _fail(str(started.get("reason","거래 처리 중입니다")))
	# Migration inside _start or a day boundary must not spend a stale quote.
	var day: int=_stock_day()
	quoted=quote_buy(key)
	if not quoted.ok:owner._busy=false;return quoted
	var row: Dictionary=quoted.row
	phase=FRAME_HITCH.detail_next("trade.requote",phase)
	# A first purchase of an item class may register its catalog record here.
	var catalog_size: int=world.catalog_db.get("아이템",[]).size()
	var item_db_size: int=world.item_db.size()
	# The purchase only adds the bought stack: the staged table shares the
	# bag's other entries instead of deep-copying every physical item.
	var bless: int=int(row.get("bless_raw",1))
	var supplied: Dictionary=world.stage_source_item_grants([{"item_class_id":int(row.item_class_id),"amount":int(row.bundle_size),"bless_raw":bless,"enchant":0}],{"kind":"trade523_local","listing_key":key,"bundle_size":int(row.bundle_size),"bundle_price":int(row.bundle_price),"price_basis":str(row.price_basis),"bless_raw":bless},true)
	if not supplied.get("ok",false):
		owner._busy=false
		return _fail(str(supplied.get("error","원본 아이템 공급 실패")))
	phase=FRAME_HITCH.detail_next("trade.stage",phase)
	var staged: Dictionary=supplied.overrides
	var inventory: Dictionary=staged.inventory
	if int(inventory.get(DIAMOND,0))<int(row.bundle_price):
		owner._busy=false
		return _fail("다이아가 부족합니다")
	inventory[DIAMOND]=int(inventory[DIAMOND])-int(row.bundle_price)
	if int(inventory[DIAMOND])==0:inventory.erase(DIAMOND)
	var trade: Dictionary=state()
	if trade.is_empty() or day!=_stock_day():
		owner._busy=false
		return _fail("재고 초기화 시각 또는 저장 상태가 바뀌었습니다 · 다시 확인해 주세요")
	if int(trade.approx_day)!=day:trade.approx_used={}
	trade.approx_day=day
	if row.has("stock_key"):
		# Blessed scrolls: one shared daily unit stock per scroll and bless state.
		var stock_key: String=str(row.stock_key)
		var sold: int=int(trade.approx_used.get(stock_key,0))+int(row.bundle_size)
		if sold>BLESSED_DAILY_UNITS:
			owner._busy=false
			return _fail("오늘 구매할 수 있는 매물이 없습니다")
		trade.approx_used[stock_key]=sold
	else:trade.approx_used[key]=1
	var next: Dictionary=owner.export_state()
	next[STATE_KEY]=trade
	phase=FRAME_HITCH.detail_next("trade.prepare",phase)
	var result: Dictionary=owner._commit(next,inventory,int(staged.gold),staged.item_instances,int(world.next_item_instance_id))
	phase=FRAME_HITCH.detail_next("trade.commit",phase)
	if not result.get("ok",false):return _fail(str(result.get("reason","저장 실패")))
	_after_change(catalog_size,item_db_size)
	FRAME_HITCH.detail("trade.after_change",phase)
	return {"ok":true,"item_class_id":int(row.item_class_id),"message":"%s 구매 완료 · %d 다이아 (TWILIGHT 매물)" % [str(row.name),int(row.bundle_price)]}

## --- Legacy escrow -----------------------------------------------------------

## Keep old callers fail-closed. There is no quote, fee, debit or escrow writer
## for a new user listing, even if called without the original UI.
func quote_sell(_reference: String, _quantity: int, _price: int) -> Dictionary:
	return {"ok":false,"code":"trade_sale_registration_removed","reason":"신규 판매 등록은 제공하지 않습니다."}

func register(reference: String, quantity: int, price: int) -> Dictionary:
	return quote_sell(reference,quantity,price)

static func settlement(price: int) -> Dictionary:
	var tax: int=price*TAX_PERCENT/100
	return {"gross":price,"tax":tax,"net":price-tax}

static func _status_at(row: Dictionary, now: int) -> String:
	var sold: bool=int(row.sell_at)>=0 and int(row.sell_at)<=now and int(row.sell_at)<int(row.expires_at)
	return "sold" if sold else ("expired" if now>=int(row.expires_at) else "selling")

## A small read-only scan, without cloning inventory, escrow or history for
## ordinary search. A malformed legacy save is never cleared here.
func has_reclaimable() -> bool:
	if not state_problem().is_empty():return false
	var trade: Dictionary=_saved_trade()
	var now: int=_now()
	for row: Dictionary in trade.listings.values():
		if _status_at(row,now)!="sold":return true
	return false

## My listings with their status now: selling / sold / expired.
func my_listings() -> Array:
	var now: int=_now()
	var found: Array=[]
	var trade: Dictionary=state()
	var ids: Array=trade.get("listings",{}).keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a)<int(b))
	for id: String in ids:
		var row: Dictionary=trade.listings[id].duplicate(true)
		row["id"]=id
		row["status"]=_status_at(row,now)
		row["remaining_seconds"]=maxi(0,int(row.expires_at)-now)
		row.merge(settlement(int(row.price)),true)
		found.append(row)
	return found

## 판매 취소 (selling) / 회수 (expired): the goods go back to the bag.
func take_back(id: String) -> Dictionary:
	var blocked: String=state_problem()
	if not blocked.is_empty():return _fail(blocked+" · 기존 저장 보존")
	var row: Dictionary={}
	for listing: Dictionary in my_listings():
		if str(listing.id)==id:row=listing
	if row.is_empty():return _fail("판매 목록에 없는 아이템입니다")
	if str(row.status)=="sold":return _fail("이미 판매된 아이템은 정산 탭에서 정산하세요")
	var owner: Object=shop()
	var started: Dictionary=owner._start()
	if not started.get("ok",false):return _fail(str(started.get("reason","거래 처리 중입니다")))
	var inventory: Dictionary=world.inventory.duplicate(true)
	var instances: Dictionary=world.item_instances.duplicate(true)
	var gold: int=int(world.gold)
	var name: String=str(row.name)
	match str(row.kind):
		"instance":
			var uid: String=str(row.instance_id)
			if instances.has(uid):
				owner._busy=false
				return _fail("같은 장비 개체가 이미 있습니다 · 판매 보존")
			instances[uid]=row.instance
			inventory[name]=int(inventory.get(name,0))+1
		"stack":
			inventory[name]=int(inventory.get(name,0))+int(row.quantity)
		"native_stack":
			var supplied: Dictionary=world.stage_source_item_grants([{"item_class_id":int(row.item_class_id),"amount":int(row.quantity),"bless_raw":1,"enchant":0}],{"kind":"trade523_return","listing_id":id,"registered_physical_id":str(row.get("instance_id",""))})
			if not supplied.get("ok",false):
				owner._busy=false
				return _fail(str(supplied.get("error","원본 아이템 반환 실패 · 판매 보존")))
			inventory=supplied.overrides.inventory
			instances=supplied.overrides.item_instances
			gold=int(supplied.overrides.gold)
	var trade: Dictionary=state()
	trade.listings.erase(id)
	var next: Dictionary=owner.export_state()
	next[STATE_KEY]=trade
	var result: Dictionary=owner._commit(next,inventory,gold,instances,int(world.next_item_instance_id))
	if not result.get("ok",false):return _fail(str(result.get("reason","저장 실패")))
	_after_change()
	return {"ok":true,"message":("%s 판매 취소" if str(row.status)=="selling" else "%s 회수 완료") % name}

## 정산: every sold listing's net 다이아 (gross - tax) into the bag.
func settle_all() -> Dictionary:
	var blocked: String=state_problem()
	if not blocked.is_empty():return _fail(blocked+" · 기존 저장 보존")
	var sold: Array=[]
	for row: Dictionary in my_listings():
		if str(row.status)=="sold":sold.append(row)
	if sold.is_empty():return _fail("정산할 아이템이 없습니다")
	var owner: Object=shop()
	var started: Dictionary=owner._start()
	if not started.get("ok",false):return _fail(str(started.get("reason","거래 처리 중입니다")))
	var trade: Dictionary=state()
	var inventory: Dictionary=world.inventory.duplicate(true)
	var total: int=0
	var now: int=_now()
	for row: Dictionary in sold:
		total+=int(row.net)
		trade.listings.erase(str(row.id))
		trade.history.append({"name":str(row.name),"item_class_id":int(row.item_class_id),"quantity":int(row.quantity),"price":int(row.price),"gross":int(row.gross),"net":int(row.net),"sold_at":int(row.sell_at),"at":now})
	var kept: Array=[]
	for entry_value: Dictionary in trade.history:
		if now-int(entry_value.at)<=HISTORY_DAYS*86400:kept.append(entry_value)
	trade.history=kept
	inventory[DIAMOND]=int(inventory.get(DIAMOND,0))+total
	var next: Dictionary=owner.export_state()
	next[STATE_KEY]=trade
	var result: Dictionary=owner._commit(next,inventory,int(world.gold),world.item_instances.duplicate(true),int(world.next_item_instance_id))
	if not result.get("ok",false):return _fail(str(result.get("reason","저장 실패")))
	_after_change()
	return {"ok":true,"total":total,"count":sold.size(),"message":"정산 완료 · %d 다이아 (%d건)" % [total,sold.size()]}

func history() -> Array:
	var rows: Array=state().get("history",[]).duplicate(true)
	rows.reverse()
	return rows

## `catalog_size`/`item_db_size`: the catalog lengths before the change. A
## purchase only appends records, so only those are weighed (the full pass
## over every catalog record took 2.4-2.9 s per purchase on a PC).
func _after_change(catalog_size: int=-1,item_db_size: int=-1) -> void:
	if world==null:return
	var phase: int=FRAME_HITCH.now()
	if catalog_size>=0 and item_db_size>=0 and world.has_method("_index_item_weights_appended"):world.call("_index_item_weights_appended",catalog_size,item_db_size)
	elif world.has_method("_index_item_weights"):world.call("_index_item_weights")
	phase=FRAME_HITCH.detail_next("trade.after_weights",phase)
	var owner: Object=world.get("hud")
	if owner!=null and owner.has_method("refresh_inventory"):owner.call("refresh_inventory",world.inventory)
	phase=FRAME_HITCH.detail_next("trade.after_bag",phase)
	if world.has_method("publish_bag_change_hud"):world.publish_bag_change_hud("trade523_market._after_change")
	FRAME_HITCH.detail("trade.after_hud",phase)

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"reason":message,"error":message}
