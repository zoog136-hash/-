extends SceneTree
## No-pack synthetic test (2026-12-10, market_removal_policy523.gd): the
## dated-deletion removal ("-MM/DD 삭제", removed_items523) no longer hides
## original market offers that still sell, the Package tab sells every
## displayed row (user decision PACKAGE_SELL_ALL_USER_DECISION_20261210), other
## tabs list only inside their sale window, and the base retired list that
## catalog registration and the sealed bakes read never depends on the clock.
## ItemClass IDs below are real removed_items523 members (so the removal bit is
## the real one); every row, name, date and price is a synthetic fixture.
## The fake Host carries the world methods the runtime's install/resolve paths
## call: with the original pack those paths reach
## source523_cash_packages.native_equipment/native_record and
## patch523_item_inventory.period_record, which read
## world._catalog_item_from_source_id (answered here by world.gd's own index
## contract over the Host catalog). A SCRIPT ERROR anywhere in the run (e.g. a
## method the Host lacks) fails the test through the ScriptErrors logger
## instead of only being logged.
## Package box contents (2026-12-10 pack run: 13 of 21 Package boxes refused
## "사용할 수 없는 물품입니다. · 상자 보존" because their rows were dated items no
## offer names): what a Package offer's box delivers, through a nested box, is
## exempt and kept at run time and the box opens through
## source523_cash_packages; a non-Package offer's box rows follow that offer
## (2026-12-23: ten such boxes were sold but refused to open): usable inside its
## sale window or until their own deletion date, removed afterwards; a 2026-12-08 box-row removal (cash_box_removed523) stays out;
## a refused box always shows its reason, also while the original 카드 뽑기
## window drops show_message.
const Runtime = preload("res://scripts/shop/source523_shop_runtime.gd")
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const POLICY = preload("res://scripts/shop/market_removal_policy523.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const RUNTIME_RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const Writer = preload("res://scripts/skills/save_writer.gd")
const CashPackages = preload("res://scripts/shop/source523_cash_packages.gd")
const CashSelect = preload("res://scripts/shop/source523_cash_select.gd")
const BOX_REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
## 366184/366204: Package-tab boxes; 366224: in-period non-Package offer;
## 374534: ended non-Package offer (deletion 12/31 not yet passed on 12/10);
## 374654: dated item in no offer.
const PKG_ENDED := 366184
const PKG_OFF_SALE := 366204
const OPEN_ITEM := 366224
const ENDED_ITEM := 374534
const LOOSE_ITEM := 374654
## Box rows (real removed_items523 members, named by no offer): PKG_ENDED's
## bag gives PKG_CONTENT and the nested selection box PKG_NESTED, which gives
## NESTED_CONTENT; OPEN_ITEM (non-Package) is a bag giving OTHER_CONTENT.
## BOX_ROW_REMOVED (할로윈 영웅 카드 선택 상자) is a cash_box_removed523 row and
## a dated removal at once.
const PKG_CONTENT := 365543
const PKG_NESTED := 374818
const NESTED_CONTENT := 361032
const OTHER_CONTENT := 366154
const BOX_ROW_REMOVED := 374678
## 켄트 성의 전리품(성장) and its 만능 충전석(각인): siege-only removals that only
## the castle owners' shop (CastleClanBM) names, OnSale with an open window.
const SIEGE_BOX := 203672
const SIEGE_CONTENT := 203712
const SIEGE_OFFER := 2901
var checks: int = 0
var failures: Array[String] = []

## Collects the engine SCRIPT ERRORs of this run (Logger callbacks may come
## from any thread).
class ScriptErrors extends Logger:
	var mutex := Mutex.new()
	var lines: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT: return
		var where: String = "%s:%d %s" % [file, line, function]
		for backtrace: ScriptBacktrace in script_backtraces:
			if backtrace != null and backtrace.get_frame_count() > 0:
				where = "%s:%d %s" % [backtrace.get_frame_file(0), backtrace.get_frame_line(0), backtrace.get_frame_function(0)]
				break
		mutex.lock()
		lines.append("%s @ %s" % [rationale if not rationale.is_empty() else code, where])
		mutex.unlock()
	func _log_message(_message: String, _error: bool) -> void: pass
	func count() -> int:
		mutex.lock()
		var result: int = lines.size()
		mutex.unlock()
		return result
	func first(limit: int) -> Array:
		mutex.lock()
		var result: Array = lines.slice(0, limit)
		mutex.unlock()
		return result

class Host extends Node:
	var inventory: Dictionary = {"다이아":100000}
	var gold: int = 10000
	var level: int = 80
	var patch523_owner_state_problem: String = ""
	var item_instances: Dictionary = {}
	var next_item_instance_id: int = 1
	var pending_map_save_record: Dictionary = {}
	var item_db: Array = []
	var catalog_db: Dictionary = {"아이템":[]}
	var item_weight_index: Dictionary = {}
	var catalog_item_by_source_id: Dictionary = {}
	var catalog_item_variant_count: Dictionary = {} # world.gd: name -> count
	var item_life523 = preload("res://scripts/loot/item_life523.gd").new()
	var _source_index_size: int = -1
	## Every sourceId the runtime asked for -> whether a record answered.
	var source_lookups: Dictionary = {}
	var source_shop
	var path: String = "user://market-dated-removal-unit.json"
	func _find_catalog_item_record(name: String) -> Dictionary:
		for row: Dictionary in catalog_db["아이템"] + item_db:
			if row.name == name: return row
		return {}
	func _index_item_weights() -> void:
		for row: Dictionary in catalog_db["아이템"] + item_db: item_weight_index[str(row.name)] = int(row.get("weight",3))
		_index_source_ids()
	## world.gd contract (_index_catalog / _catalog_item_from_source_id): the
	## first catalog_db["아이템"] record with this sourceId, else {}. The index
	## is rebuilt when the catalog grew (install only appends).
	func _index_source_ids() -> void:
		var rows: Array = catalog_db["아이템"]
		if rows.size() == _source_index_size: return
		catalog_item_by_source_id.clear()
		catalog_item_variant_count.clear()
		for row: Variant in rows:
			if not row is Dictionary: continue
			var source_id: String = str(row.get("sourceId", ""))
			if source_id != "" and not catalog_item_by_source_id.has(source_id): catalog_item_by_source_id[source_id] = row
			var item_name: String = str(row.get("name", ""))
			if item_name != "": catalog_item_variant_count[item_name] = int(catalog_item_variant_count.get(item_name, 0)) + 1
		_source_index_size = rows.size()
	func _catalog_item_from_source_id(source_id: String) -> Dictionary:
		_index_source_ids()
		var found: Variant = catalog_item_by_source_id.get(source_id, {})
		var record: Dictionary = found as Dictionary if found is Dictionary else {}
		source_lookups[source_id] = not record.is_empty()
		return record
	## A direct scan, to prove the index answers as world.gd's would.
	func scan_source_id(source_id: String) -> Dictionary:
		for row: Variant in catalog_db["아이템"]:
			if row is Dictionary and str(row.get("sourceId", "")) == source_id: return row
		return {}
	func _enhancement_kind_for_record(_record: Dictionary) -> String: return ""
	func _item_locked(_name: String, _id: String) -> bool: return false
	func _carrying_capacity() -> int: return 100000
	func _save_game(_quiet: bool, override: Dictionary = {}) -> Error:
		var data: Dictionary = {"inventory":inventory,"gold":gold,"item_instances":item_instances,"next_item_instance_id":next_item_instance_id,Runtime.SAVE_KEY:source_shop.export_state()}
		data.merge(override,true)
		var result: Error = Writer.write(path,data)
		if result == OK: pending_map_save_record.clear()
		return result

## The HUD contract the box owner talks to. Like renewal_hud.show_message,
## show_message drops the line while the original 카드 뽑기 window is open.
class CashHud extends Node:
	var messages: Array = []
	var system_messages: Array = []
	var logs: Array = []
	var reveal_open: bool = false
	func original_gacha_reveal_open() -> bool: return reveal_open
	func show_message(text: String) -> void:
		if reveal_open: return
		messages.append(text)
	func show_source_system_message(text: String, priority: int) -> Dictionary:
		system_messages.append([text, priority])
		return {"ok":true}
	func append_log(text: String) -> void: logs.append(text)
	func refresh_inventory(_inventory: Dictionary) -> void: pass
	func present_card_reveal(_category: String, _awarded: Dictionary, _fusion: bool) -> void: pass

## A small world for source523_cash_packages.try_use/open (as
## source523_cash_box_open_test's host).
class CashHost extends Node:
	var inventory: Dictionary = {}
	var item_instances: Dictionary = {}
	var next_item_instance_id: int = 1
	var item_db: Array = []
	var catalog_db: Dictionary = {"아이템":[], "변신":[], "마법인형":[], "성물":[]}
	var carried_weight = preload("res://scripts/loot/carried_weight523.gd").new()
	var item_weight_index: Dictionary = {}
	var job_class: String = ""
	var hud: CashHud = CashHud.new()
	var saves: int = 0
	func _ready() -> void: add_child(hud)
	func _find_catalog_item_record(name: String, _source_id: String = "") -> Dictionary:
		for row: Dictionary in catalog_db["아이템"] + item_db:
			if row.name == name: return row
		return {}
	func _catalog_item_from_source_id(_id: String) -> Dictionary: return {}
	func _index_item_weights() -> void: pass
	func _index_item_weights_appended(_catalog_size: int, _item_db_size: int) -> void: pass
	func _enhancement_kind_for_record(_record: Dictionary) -> String: return ""
	func _carrying_capacity() -> int: return 100000
	func _save_game(_quiet: bool, _override: Dictionary = {}, _movement: Dictionary = {}, _validate_only: bool = false, _background: bool = false) -> Error:
		saves += 1
		return OK
	func _request_general_save() -> void: pass
	func _queue_inventory_hud_refresh() -> void: pass
	func _update_hud(_by: String = "outside") -> void: pass
	func publish_bag_change_hud(by: String = "outside") -> void: _update_hud(by)

func _init() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)
		print("FAIL ", message)

func at(text: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(text))

const LABELS := {PKG_ENDED:"합성 패키지 상자 A-02/24 삭제", PKG_OFF_SALE:"합성 패키지 상자 B-11/30 삭제",
	OPEN_ITEM:"합성 일반 상자 C-02/17 삭제", ENDED_ITEM:"[BM][럭키백] 합성 일반 상자 D - 26/12/31 삭제", LOOSE_ITEM:"합성 이벤트 물품-12/31 삭제"}
## purchase -> [category, product item, from id, to id, OnSale, server set]
const OFFERS := {2001:[1, PKG_ENDED, 3, 4, true, 999], 2002:[1, PKG_OFF_SALE, 5, 6, false, 0],
	2003:[2, OPEN_ITEM, 5, 6, true, 0], 2004:[2, ENDED_ITEM, 3, 4, true, 0]}

func tables() -> Dictionary:
	var t: Dictionary = {}
	for table: String in Catalog.REQUIRED_TABLES: t[table] = []
	var desc: int = 10
	for id: int in LABELS:
		desc += 1
		t.ItemClass.append({"ID":id,"Name":"fixture %d" % id,"DescID":desc,"Cost":1})
		t.DescData_Korean.append({"ID":desc,"Description":LABELS[id]})
	t.IntangibleItemClass = [{"ID":2,"Name":"Gem"}]
	t.Currency = [{"ID":4,"Name":"Gem","DescID":0}]
	t.CurrencyUnitClass = [{"ID":1,"CurrencyID":4,"UnitID":34,"ClassID":2,"ForGive":true,"ConsumePriority":0}]
	t.DateTimes_Korean = [{"ID":1,"Year":2016,"Month":1,"Day":1,"Hour":0,"Minute":0},{"ID":2,"Year":2099,"Month":12,"Day":31,"Hour":23,"Minute":59},
		{"ID":3,"Year":2026,"Month":11,"Day":1,"Hour":10,"Minute":0},{"ID":4,"Year":2026,"Month":11,"Day":30,"Hour":10,"Minute":0},
		{"ID":5,"Year":2026,"Month":12,"Day":1,"Hour":10,"Minute":0},{"ID":6,"Year":2027,"Month":2,"Day":17,"Hour":10,"Minute":0}]
	t.MarketPayment_Korean = [{"ID":1,"UnitID":201,"ClassID":4,"Amount":120,"MarketPaymentTypeID":4,"ClassChangeDiscount":false}]
	t.ServerLimit = [{"ID":1,"ServerLimitSetID":999,"WorldNo":77,"ServiceRegionCode":"JP"}]
	for purchase: int in OFFERS:
		var spec: Array = OFFERS[purchase]
		t.MarketProduct.append({"ID":purchase,"UnitID":4,"ClassID":int(spec[1]),"Amount":1})
		t.MarketPurchase_Korean.append({"ID":purchase,"MarketPaymentID":1,"DescID":11,"DescriptionDescID":11,"EffectiveFromId":int(spec[2]),"EffectiveToId":int(spec[3]),"OnSale":bool(spec[4])})
		t.MarketPurchaseProduct.append({"MarketPurchaseID":purchase,"MarketProductID":purchase})
		t.MarketDisplay.append({"ID":purchase,"PurchaseID":purchase,"DisplayIndex":purchase})
		if int(spec[5]) > 0: t.MarketPurchaseServerLimitGroup.append({"MarketPurchaseID":purchase,"ServerLimitSetID":int(spec[5])})
	return t

## The policy reads the full original rows (category, DisplayCategoryTypeID).
func policy_rows(t: Dictionary) -> Dictionary:
	var rows: Dictionary = t.duplicate(true)
	rows.MarketDisplayCategoryType = [{"ID":1,"Name":"Package","DescID":0,"DisplayOnBmShopCategory":true},{"ID":2,"Name":"Daily","DescID":0,"DisplayOnBmShopCategory":true},
		{"ID":43,"Name":"CastleClanBM","DescID":0,"DisplayOnBmShopCategory":false}]
	rows.MarketDisplay = [{"ID":SIEGE_OFFER,"PurchaseID":SIEGE_OFFER,"DisplayIndex":0,"DisplayCategoryTypeID":43}]
	rows.MarketProduct.append({"ID":SIEGE_OFFER,"UnitID":4,"ClassID":SIEGE_BOX,"Amount":1})
	rows.MarketPurchase_Korean.append({"ID":SIEGE_OFFER,"MarketPaymentID":1,"DescID":11,"DescriptionDescID":11,"EffectiveFromId":5,"EffectiveToId":6,"OnSale":true})
	rows.MarketPurchaseProduct.append({"MarketPurchaseID":SIEGE_OFFER,"MarketProductID":SIEGE_OFFER})
	for purchase: int in OFFERS: rows.MarketDisplay.append({"ID":purchase,"PurchaseID":purchase,"DisplayIndex":purchase,"DisplayCategoryTypeID":int(OFFERS[purchase][0])})
	# Box rules as the original definitions hold them (ItemBonus -> Bonus ->
	# BonusType; LuckyBagEntityView; Reward / SelectReward / SelectRewardEntity).
	rows.BonusType = [{"ID":71,"Name":"LuckyBagClassID"},{"ID":72,"Name":"SelectRewardClassID"}]
	rows.Bonus = [{"ID":81,"BonusTypeID":71,"Value":501},{"ID":82,"BonusTypeID":72,"Value":601},{"ID":83,"BonusTypeID":71,"Value":502},{"ID":84,"BonusTypeID":71,"Value":504}]
	rows.ItemBonus = [{"ID":91,"ItemClassID":PKG_ENDED,"BonusID":81},{"ID":92,"ItemClassID":PKG_NESTED,"BonusID":82},{"ID":93,"ItemClassID":OPEN_ITEM,"BonusID":83},{"ID":94,"ItemClassID":SIEGE_BOX,"BonusID":84}]
	rows.LuckyBagEntityView = [{"ID":901,"LuckyBagClassID":501,"LuckyBagEntityTypeID":1,"ItemClassID":PKG_CONTENT,"ItemAmount":2},
		{"ID":902,"LuckyBagClassID":501,"LuckyBagEntityTypeID":1,"ItemClassID":PKG_NESTED,"ItemAmount":1},
		{"ID":903,"LuckyBagClassID":501,"LuckyBagEntityTypeID":0,"ItemClassID":BOX_ROW_REMOVED,"ItemAmount":1,"Probability":10},
		{"ID":904,"LuckyBagClassID":502,"LuckyBagEntityTypeID":1,"ItemClassID":OTHER_CONTENT,"ItemAmount":1},
		{"ID":905,"LuckyBagClassID":504,"LuckyBagEntityTypeID":1,"ItemClassID":SIEGE_CONTENT,"ItemAmount":1}]
	rows.Reward = [{"ID":601,"RewardTypeID":111,"RewardClassID":701},{"ID":602,"RewardTypeID":2,"RewardClassID":NESTED_CONTENT,"Amount":1}]
	rows.SelectReward = [{"ID":701,"SelectMaxCount":1}]
	rows.SelectRewardEntity = [{"ID":711,"SelectRewardID":701,"RewardID":602}]
	return rows

func _open_boxes() -> void:
	CashPackages.reset()
	var all: int = CashPackages.ALL_CLASSES
	CashPackages._definitions[PKG_ENDED] = {"kind":"bag", "item_class_id":PKG_ENDED, "lucky_bag_class_id":501, "entries":[
		{"entity_id":901, "item_class_id":PKG_CONTENT, "amount":2, "given":true, "probability":0, "limit_class":all, "bless":1, "enchant":0},
		{"entity_id":902, "item_class_id":PKG_NESTED, "amount":1, "given":true, "probability":0, "limit_class":all, "bless":1, "enchant":0}]}
	CashPackages._definitions[PKG_NESTED] = {"kind":"select", "item_class_id":PKG_NESTED, "reward_id":601, "select_reward_id":701, "root_class_id":0, "max":1, "entries":[
		{"entity_id":711, "reward_id":602, "item_class_id":NESTED_CONTENT, "amount":1, "class_id":0, "bless":1}]}
	CashPackages._definitions[OPEN_ITEM] = {"kind":"bag", "item_class_id":OPEN_ITEM, "lucky_bag_class_id":502, "entries":[
		{"entity_id":904, "item_class_id":OTHER_CONTENT, "amount":1, "given":true, "probability":0, "limit_class":all, "bless":1, "enchant":0}]}
	CashPackages._definitions[PKG_OFF_SALE] = {"kind":"bag", "item_class_id":PKG_OFF_SALE, "lucky_bag_class_id":503, "entries":[
		{"entity_id":905, "item_class_id":LOOSE_ITEM, "amount":1, "given":true, "probability":0, "limit_class":all, "bless":1, "enchant":0}]}
	CashPackages._names[PKG_NESTED] = "합성 중첩 상자"
	var host := CashHost.new()
	host.catalog_db["아이템"].append_array([
		{"name":"합성 패키지 상자", "source":CashPackages.TAG, "source_item_class_id":PKG_ENDED, "weight":0},
		{"name":"합성 중첩 상자", "source":CashPackages.TAG, "source_item_class_id":PKG_NESTED, "weight":0},
		{"name":"합성 일반 상자", "source":CashPackages.TAG, "source_item_class_id":OPEN_ITEM, "weight":0},
		{"name":"합성 제거 상자", "source":CashPackages.TAG, "source_item_class_id":PKG_OFF_SALE, "weight":0},
		{"name":"합성 구성품", "source_item_class_id":PKG_CONTENT, "weight":1, "slot":"consumable"},
		{"name":"합성 중첩 구성품", "source_item_class_id":NESTED_CONTENT, "weight":1, "slot":"consumable"},
		{"name":"합성 일반 구성품", "source_item_class_id":OTHER_CONTENT, "weight":1, "slot":"consumable"}])
	host.inventory = {"합성 패키지 상자":1, "합성 일반 상자":1, "합성 제거 상자":1}
	root.add_child(host)
	await process_frame
	check(CashPackages.roll_bag(CashPackages.definition(PKG_ENDED), 0, RandomNumberGenerator.new()).get("ok", false), "the Package bag rolls its dated rows")
	check(CashPackages.try_use(host, "합성 패키지 상자"), "the bag's use reaches the cash box owner")
	# With the original pack installed the dated row's ItemClass resolves to its
	# original catalog name ("할파스의 성장 스톤 주머니" in the 523 pack), not the
	# fixture's; count what the box gave apart from the boxes themselves.
	var given: int = 0
	for key: Variant in host.inventory:
		if str(key) not in ["합성 패키지 상자", "합성 일반 상자", "합성 제거 상자", "합성 중첩 상자"]: given += int(host.inventory[key])
	check(int(host.inventory.get("합성 패키지 상자", 0)) == 0 and given == 2 and int(host.inventory.get("합성 중첩 상자", 0)) == 1 and int(host.inventory.get("합성 일반 상자", 0)) == 1,
		"the Package box opens and gives its dated row and the nested box: %s / %s" % [host.inventory, host.hud.messages])
	var choices: Array = CashPackages.options(CashPackages.definition(PKG_NESTED), 0)
	check(choices.size() == 1 and int(choices[0].item_class_id) == NESTED_CONTENT, "the nested selection box offers its dated row: %s" % [choices])
	var select: Node = CashSelect.new()
	select.configure(host, "합성 중첩 상자", choices)
	host.add_child(select)
	check(select.claim_entity(711), "the nested box opens through its selection owner: %s" % [select.last_result])
	check(int(host.inventory.get("합성 중첩 상자", 0)) == 0 and int(host.inventory.get("합성 중첩 구성품", 0)) == 1, "the nested box gives its dated row: %s" % [host.inventory])
	# A non-Package box a player holds opens, also after its offer ended.
	var held: Dictionary = host.inventory.duplicate()
	check(CashPackages.try_use(host, "합성 일반 상자"), "the non-Package box reaches the owner")
	check(int(host.inventory.get("합성 일반 상자", 0)) == 0 and host.inventory.keys().any(func(key: Variant) -> bool: return int(host.inventory[key]) > int(held.get(key, 0))), "the held non-Package box opens and gives its dated row: %s / %s" % [host.inventory, host.hud.messages])
	# A box row no displayed offer gives: refused, with the reason.
	host.hud.messages.clear()
	held = host.inventory.duplicate()
	check(CashPackages.try_use(host, "합성 제거 상자"), "the box with a removed row reaches the owner")
	check(host.inventory == held, "the box with a removed row stays")
	check(host.hud.messages.size() == 1 and str(host.hud.messages[0]).begins_with(RETIRED.REASON), "the refusal shows its reason: %s" % [host.hud.messages])
	# While the original 카드 뽑기 window drops show_message, a refusal still
	# reaches the screen (explicit system message, priority 2) and the log.
	host.hud.messages.clear()
	host.hud.reveal_open = true
	CashPackages.try_use(host, "합성 제거 상자")
	check(host.hud.messages.is_empty() and host.hud.system_messages.size() == 1 and str(host.hud.system_messages[0][0]).begins_with(RETIRED.REASON) and int(host.hud.system_messages[0][1]) == 2,
		"a refusal under the card window is shown as a system message: %s" % [host.hud.system_messages])
	check(host.hud.logs.filter(func(line: String) -> bool: return line.begins_with(RETIRED.REASON)).size() == 1 and str(host.hud.logs.back()).begins_with(RETIRED.REASON), "and logged: %s" % [host.hud.logs])
	host.hud.reveal_open = false
	print("MARKET_DATED_REMOVAL523_BOXES ", JSON.stringify({"inventory":host.inventory, "messages":host.hud.messages, "system_messages":host.hud.system_messages, "saves":host.saves}))
	CashPackages.reset()
	host.queue_free()
	await process_frame

func catalog_from(t: Dictionary) -> RefCounted:
	var provenance: Dictionary = {}
	for table: String in t: provenance[table] = {"packed_rows":t[table].size()}
	var pack: Dictionary = {"schema":Catalog.SCHEMA,"patch":523,"source_zip_sha256":Catalog.SOURCE_SHA256,"tables":t,"provenance":provenance}
	var path: String = "user://market-dated-removal-fixture.json"
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(pack));file.close()
	var result := Catalog.new()
	check(result.load_pack(path,FileAccess.get_sha256(path)), "synthetic catalog validates")
	return result

func _run() -> void:
	var script_errors := ScriptErrors.new()
	OS.add_logger(script_errors)
	var t: Dictionary = tables()
	for id: int in LABELS: check(REMOVED.item(id), "fixture id %d is a real removed_items523 member" % id)
	POLICY.fixture_rows = policy_rows(t)
	POLICY.reset()
	var clock: Dictionary = {"now":at("2026-12-10T03:00:00"), "reads":0}
	POLICY.test_clock = func() -> int:
		clock.reads += 1
		return int(clock.now)

	# 1. Base list (catalog registration, sealed bakes): date-independent.
	var ids: Array = LABELS.keys()
	ids.sort()
	var base_a: Array = ids.map(func(id: int) -> bool: return RETIRED.item(id))
	var exempt_a: Array = ids.map(func(id: int) -> bool: return POLICY.exempt(id))
	clock.now = at("2031-07-01T00:00:00")
	POLICY.reset()
	var base_b: Array = ids.map(func(id: int) -> bool: return RETIRED.item(id))
	var exempt_b: Array = ids.map(func(id: int) -> bool: return POLICY.exempt(id))
	check(base_a == base_b and exempt_a == exempt_b, "base retired list and exemption identical under two clocks %s %s" % [base_a, base_b])
	check(int(clock.reads) == 0, "base retired list / exemption never read the clock (reads=%d)" % int(clock.reads))
	check(not RETIRED.item(PKG_ENDED) and not RETIRED.item(PKG_OFF_SALE), "Package offer items are no folded removal (registration keeps them)")
	check(not RETIRED.item(OPEN_ITEM) and not RETIRED.item(ENDED_ITEM), "items of displayed OnSale offers are no folded removal, whatever the date")
	check(RETIRED.item(LOOSE_ITEM), "a dated item in no offer stays removed")
	check(POLICY.package_offers() == [2001, 2002], "Package tab offers come from MarketDisplayCategoryType Package: %s" % [POLICY.package_offers()])
	# Package box contents (bag -> nested selection box -> row), date-independent.
	for id: int in [PKG_CONTENT, PKG_NESTED, NESTED_CONTENT, OTHER_CONTENT, BOX_ROW_REMOVED]: check(REMOVED.item(id), "box row %d is a real removed_items523 member" % id)
	check(BOX_REMOVED.item(BOX_ROW_REMOVED), "box row %d is a cash_box_removed523 row" % BOX_ROW_REMOVED)
	var rows_a: Array = [PKG_CONTENT, PKG_NESTED, NESTED_CONTENT, OTHER_CONTENT, BOX_ROW_REMOVED].map(func(id: int) -> Array: return [RETIRED.item(id), POLICY.exempt(id), POLICY.package_item(id)])
	clock.now = at("2026-12-10T03:00:00")
	POLICY.reset()
	var rows_b: Array = [PKG_CONTENT, PKG_NESTED, NESTED_CONTENT, OTHER_CONTENT, BOX_ROW_REMOVED].map(func(id: int) -> Array: return [RETIRED.item(id), POLICY.exempt(id), POLICY.package_item(id)])
	check(rows_a == rows_b and int(clock.reads) == 0, "box-content exemption identical under two clocks, clock never read: %s %s reads=%d" % [rows_a, rows_b, int(clock.reads)])
	for id: int in [PKG_CONTENT, PKG_NESTED, NESTED_CONTENT]:
		check(POLICY.exempt(id) and POLICY.package_item(id) and not RETIRED.item(id), "Package box content %d (nested too) is exempt, a package item and no folded removal" % id)
	check(POLICY.package_box_contents() == [NESTED_CONTENT, PKG_CONTENT, PKG_NESTED], "Package box contents no offer names: %s" % [POLICY.package_box_contents()])
	check(POLICY.exempt(OTHER_CONTENT) and not POLICY.package_item(OTHER_CONTENT) and not RETIRED.item(OTHER_CONTENT), "a listed non-Package offer's box row %d is exempt, but no package item" % OTHER_CONTENT)
	check(not POLICY.exempt(BOX_ROW_REMOVED) and RETIRED.item(BOX_ROW_REMOVED), "a cash_box_removed523 row in a Package box stays removed")
	for id: int in [SIEGE_BOX, SIEGE_CONTENT]:
		check(REMOVED.item(id) and not POLICY.exempt(id) and not POLICY.kept_now(id, at("2026-12-10T03:00:00")) and RETIRED.item(id) and RUNTIME_RETIRED.item(id), "the castle owners' shop keeps no siege-only item: %d" % id)

	# 2. Year rule (MM/DD has no year).
	check(POLICY.deletion_time(2, 17, at("2026-12-01T10:00:00")) == at("2027-02-17T00:00:00"), "Dec sale + 02/17 -> next year (Dec->Feb rollover)")
	check(POLICY.deletion_time(12, 31, at("2026-11-01T10:00:00")) == at("2026-12-31T00:00:00"), "Nov sale + 12/31 -> same year")
	check(POLICY.deletion_time(12, 1, at("2026-12-01T10:00:00")) == at("2026-12-01T00:00:00"), "deletion on the sale's first day is that day")
	check(POLICY.deletion_time(11, 30, at("2026-12-01T10:00:00")) == at("2027-11-30T00:00:00"), "a day before the sale start -> next year")
	check(POLICY.deletion_time(2, 17, -1) == 0, "an item in no offer: deleted (no sale to place the year)")
	check(POLICY.deletion_time(2, 30, at("2026-12-01T10:00:00")) == 0, "an impossible date is deleted")
	check(POLICY.latest_on_or_before(2, 17, at("2026-12-10T00:00:00")) == at("2026-02-17T00:00:00"), "no offer: most recent 02/17 on or before 12/10 is this year's")
	check(POLICY.latest_on_or_before(12, 31, at("2027-01-05T00:00:00")) == at("2026-12-31T00:00:00"), "no offer: most recent 12/31 on or before 01/05 is last year's")
	check(POLICY.deletion_marker("상자-02/17 삭제") == Vector3i(0, 2, 17) and POLICY.deletion_marker("(삭제-2/21)") == Vector3i(0, 2, 21) and POLICY.deletion_marker("12/30삭제") == Vector3i(0, 12, 30), "bare MM/DD markers parse (no year)")
	check(POLICY.deletion_marker("[BM][럭키백][260902] 에바의 찬란한 상자 - 27/02/24 삭제") == Vector3i(2027, 2, 24), "YY/MM/DD marker keeps its year (pack format)")
	check(POLICY.deletion_marker("- 26/11/11삭제") == Vector3i(2026, 11, 11), "YY/MM/DD without a space")
	check(POLICY.deletion_marker("획득 3시간 후 삭제") == Vector3i.ZERO and POLICY.deletion_marker("13/40 삭제") == Vector3i.ZERO, "lifetime notes and invalid dates are no marker")

	# 3. Run time on 2026-12-10 12:00 KST.
	clock.now = at("2026-12-10T03:00:00")
	POLICY.reset()
	check(not RUNTIME_RETIRED.item(PKG_ENDED) and not RUNTIME_RETIRED.item(PKG_OFF_SALE), "Package items are usable at run time")
	check(not RUNTIME_RETIRED.item(OPEN_ITEM), "dated item of an in-period offer is usable")
	check(POLICY.kept_now(OTHER_CONTENT) and not RUNTIME_RETIRED.item(OTHER_CONTENT), "what an in-period offer's box gives is usable")
	check(not RUNTIME_RETIRED.item(ENDED_ITEM), "dated item whose offer ended but whose 12/31 deletion has not passed is usable (rule a)")
	check(RUNTIME_RETIRED.item(LOOSE_ITEM), "dated item in no offer stays removed at run time")
	var catalog: RefCounted = catalog_from(t)
	var host := Host.new()
	host.catalog_db["아이템"].append({"name":"다이아","slot":"currency","weight":0})
	for id: int in [PKG_ENDED, PKG_OFF_SALE, OPEN_ITEM, ENDED_ITEM]:
		host.catalog_db["아이템"].append({"name":LABELS[id],"slot":"consumable","weight":1,"stackable":true,"source":"inven","sourceId":str(id)})
	var runtime := Runtime.new()
	host.source_shop = runtime
	root.add_child(host)
	runtime.configure(host)
	runtime.bind_source(catalog)
	runtime.test_clock = func() -> int: return int(clock.now)
	# The install/resolve walk (with the original pack: native_equipment,
	# native_record, period_record) looked records up through the Host's world
	# method; each answer equals a direct catalog scan (world.gd's contract).
	var lookup_mismatch: Array = []
	for source_id: String in host.source_lookups:
		var indexed: Dictionary = host._catalog_item_from_source_id(source_id)
		var scanned: Dictionary = host.scan_source_id(source_id)
		if not (is_same(indexed, scanned) or (indexed.is_empty() and scanned.is_empty())): lookup_mismatch.append(source_id)
	check(lookup_mismatch.is_empty(), "every runtime sourceId lookup answers as world.gd's index: %s" % [lookup_mismatch.slice(0, 10)])
	for id: int in [PKG_ENDED, PKG_OFF_SALE, OPEN_ITEM, ENDED_ITEM]:
		check(str(host._catalog_item_from_source_id(str(id)).get("name", "")) == LABELS[id], "fixture record %d found by sourceId" % id)
	check(script_errors.count() == 0, "no SCRIPT ERROR while installing the catalog (a Host method missing?): %s" % [script_errors.first(5)])
	print("MARKET_DATED_REMOVAL523_LOOKUPS ", JSON.stringify({"source_lookups":host.source_lookups.size(), "found":host.source_lookups.values().count(true)}))
	check(runtime.served_here(2001) and runtime.quote(2001).get("ok", false), "ended non-KR1 Package offer is listed and buyable: %s" % [runtime.quote(2001)])
	check(runtime.served_here(2002) and runtime.quote(2002).get("ok", false), "OnSale=false Package offer is listed and buyable: %s" % [runtime.quote(2002)])
	check(runtime.served_here(2003) and runtime.quote(2003).get("ok", false), "in-period offer with a dated-removal item is listed and buyable: %s" % [runtime.quote(2003)])
	check(not runtime.served_here(2004), "ended non-Package offer is not listed")
	check(str(runtime.quote(2004).get("reason", "")) == "판매·행사 기간이 아닙니다", "ended non-Package offer refuses with the period reason: %s" % [runtime.quote(2004)])
	var bought: Dictionary = runtime.buy(2003, 1, Runtime.Delivery.BAG)
	check(bought.get("ok", false) and int(host.inventory.get(LABELS[OPEN_ITEM], 0)) == 1, "the in-period offer grants its dated item to the bag: %s" % [bought])

	# 4. After the in-period offer ends and the dates pass.
	clock.now = at("2027-03-01T03:00:00")
	check(not runtime.served_here(2003) and not runtime.quote(2003).get("ok", false), "the same offer after its EffectiveTo is not listed or sold")
	check(RUNTIME_RETIRED.item(OPEN_ITEM) and RUNTIME_RETIRED.item(ENDED_ITEM), "dated items past their date with no open offer are removed again")
	check(runtime.served_here(2001) and runtime.quote(2001).get("ok", false) and not RUNTIME_RETIRED.item(PKG_ENDED), "Package offer still sells in 2027")
	check(not RETIRED.item(OPEN_ITEM) and not RETIRED.item(PKG_ENDED), "base list unchanged by the later clock")
	for id: int in [PKG_CONTENT, PKG_NESTED, NESTED_CONTENT]:
		check(POLICY.kept_now(id) and not RUNTIME_RETIRED.item(id), "Package box content %d is kept at run time in 2027" % id)
	check(not POLICY.kept_now(OTHER_CONTENT) and RUNTIME_RETIRED.item(OTHER_CONTENT), "a non-Package box row is removed once its offer ended and its date passed")
	check(RUNTIME_RETIRED.item(BOX_ROW_REMOVED), "a cash_box_removed523 row stays removed at run time")

	# 5. The Package box opens through source523_cash_packages (bag, then the
	# nested selection box), a held non-Package box too; a box row no offer
	# gives is refused with its reason.
	await _open_boxes()

	POLICY.fixture_rows = {}
	POLICY.reset()
	POLICY.test_clock = Callable()
	host.queue_free()
	await process_frame
	check(script_errors.count() == 0, "no SCRIPT ERROR in the whole run (%d): %s" % [script_errors.count(), script_errors.first(5)])
	OS.remove_logger(script_errors)
	print("MARKET_DATED_REMOVAL523_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "script_errors":script_errors.count()}))
	quit(1 if not failures.is_empty() else 0)
