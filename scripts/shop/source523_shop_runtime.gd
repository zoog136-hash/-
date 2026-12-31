extends RefCounted
## Durable local transactions for source offers. No UI price or grant payload is trusted.
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const HELD_TRADE = preload("res://scripts/quests/quest_held_trade523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const VerifiedBytes = preload("res://scripts/io/verified_source_bytes.gd")
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const GenderChange = preload("res://scripts/characters/gender_change523.gd")
const MARKET = preload("res://scripts/shop/market_removal_policy523.gd")
const CashPackages = preload("res://scripts/shop/source523_cash_packages.gd")
const Economy = preload("res://scripts/shop/source523_shop_economy.gd")
const NpcDefinitions = preload("res://scripts/shop/source523_npc_definitions.gd")
const NpcConsumables = preload("res://scripts/shop/source523_npc_consumables.gd")
const InventoryTickets = preload("res://scripts/shop/source523_inventory_tickets.gd")
const Restoration = preload("res://scripts/shop/source523_restoration.gd")
const SHARED_RESTORATION := [236,237]
const SERVER_PROFILE = preload("res://scripts/loot/current523_server_profile.gd")
const SkillBooks = preload("res://scripts/shop/source523_skill_books.gd")
const EXACT_GRANT = preload("res://scripts/loot/exact523_grant_key.gd")
const TownNpcInputs = preload("res://scripts/npc/source523_town_npc_inputs.gd")
const GENERAL_STORE_TITLE: String = "잡화상인"
const ITEM_CLASS_MISMATCH: String = "원본 아이템 직업 조건 불일치"
const DragonJade = preload("res://scripts/shop/dragon_jade523.gd")
const NpcResets = preload("res://scripts/shop/source523_npc_resets.gd")
const Exact=preload("res://scripts/equipment523/native_catalog.gd")
const Dummy=preload("res://scripts/quests/source_dummy523.gd")
const SAVE_KEY: String = "source_shop"
const LIMIT: int = 9007199254740991
# Existing per-instance allocation guard in _grant. Stacks use one balance.
const BOUND_EQUIPMENT_GRANT_LIMIT: int = 1000
## 859 (전투 강화의 주문서), 2501 (마녀의 마력 회복제), 549, 6411, 3581 and 65291 are no
## longer bound to TWILIGHT name records (removed 2026-12-10); their goods go
## through the 523 supplier and use the original item's own owner.
const ITEM_BINDINGS: Dictionary = {3631:"명예 코인"}
const INTANGIBLE_BINDINGS: Dictionary = {2:"다이아",1:"마일리지"}
var world
## The original shop model (about 4 MB) stays loaded after boot binds it:
## reloading it after a release cost ~200 ms on desktop and ~0.9 s on the
## phone on the first owned-ticket use or shop open (523.1316
## card.ticket_preflight 937 ms). release_catalog() still drops it; any access
## to `catalog` then reads it again.
var _catalog = null
var _catalog_released: bool = false
var catalog:
	get:
		if _catalog == null and _catalog_released:
			_catalog_released = false
			var source = Catalog.session()
			_catalog = source if source.available() else null
		return _catalog
	set(value):
		if not is_same(_catalog,value):
			_buy_rows.clear()
			_buy_prices.clear()
			_server_allowed.clear()
		_catalog = value
		_catalog_released = false
var state: Dictionary = fresh_state()
var save_blocked: bool = false
var problem: String = ""
var _busy: bool = false
var _transaction_time: int = -1
var _bindings: Dictionary = {}
## Set only when the real shop recognized its historical aggregate and the
## installed original supplier can issue the same ItemClass as a physical stack.
var legacy_powder_key: String = ""
var legacy_material_keys: Dictionary = {}
var legacy_restoration_keys: Dictionary = {}
## Explicit adapters only. Missing server/calendar/price knowledge never grants access.
var server_context: Dictionary = {}
## Default calendar: Korea time with the 05:00 reset used everywhere else in
## TWILIGHT, so daily/weekly(Mon, Wed)/monthly purchase limits work without a
## policy file. A policy file can still override (null keeps limits locked).
const DEFAULT_CALENDAR_OFFSET_MINUTES: int = 540
const CastleShop = preload("res://scripts/siege523/castle_shop.gd")
const DEFAULT_PERIOD_RESET_HOUR: Dictionary = {"61":5,"71":5,"81":5,"11311":5}
var calendar_offset_minutes: Variant = DEFAULT_CALENDAR_OFFSET_MINUTES
var period_reset_hour: Dictionary = DEFAULT_PERIOD_RESET_HOUR.duplicate()
var daily_purchase_ids: Array[int] = []
var merchant_prices: Dictionary = {}
var merchant_economy: Dictionary = Economy.defaults()
var policy_sha256: String = ""
var npc_definitions = NpcDefinitions.new()
var npc_resets = NpcResets.new()
## Regression-only clock, like the existing test save writer; never supplied by UI.
var inventory_tickets = InventoryTickets.new()
var test_clock: Callable

static func fresh_state() -> Dictionary:
	return {"version":1,"revision":0,"next_order":1,"clock_highwater":0,"orders":{},"purchases":{},"cumulative":{}}

static func integer(value: Variant) -> bool:
	return Catalog._integer(value) and int(value) >= 0

static func input_identity_problem(value: Variant,model_sha256: String) -> String:
	if not value is Dictionary or value.get("payload_sha256")!=model_sha256 or not integer(value.get("payload_bytes")) or int(value.payload_bytes)<1:return "상점 주문의 실제 모델 입력 증명 불일치"
	if value.get("kind")=="twilight.source523.shop-pack-input.v1":
		return "" if value.get("declared_source_zip_sha256")==Catalog.SOURCE_SHA256 else "상점 주문의 원본 선언 불일치"
	if value.get("kind")!="twilight.source523.original-shop-input.v1":return "상점 입력 증명 종류 미지원"
	var archive: Variant=value.get("archive")
	if not archive is Dictionary or archive.get("kind")!="twilight.current523.original-definitions.v1" or archive.get("source_snapshot")!="patch523" or archive.get("source_sha256")!=Catalog.SOURCE_SHA256 or archive.get("source_bytes")!=25031173:return "상점 원본 ZIP 정체 불일치"
	return "" if value.get("projection")=="tools/shop/build_source523_shop.py" else "상점 원본 투영 계약 불일치"

static func npc_input_identity_problem(value: Variant,npc_sha256: String,shop_sha256: String) -> String:
	if not value is Dictionary or value.get("npc_model_sha256")!=npc_sha256 or value.get("shop_model_sha256")!=shop_sha256 or not integer(value.get("npc_model_bytes")) or int(value.npc_model_bytes)<1 or int(value.npc_model_bytes)>8*1024*1024:return "NPC 주문과 실제 NPC/상점 모델 입력 정체 불일치"
	if value.get("kind")=="twilight.source523.npc-original-input.v1":return "" if value.get("source_archive_sha256")==Catalog.SOURCE_SHA256 else "NPC 원본 입력 출처 불일치"
	if value.get("kind")=="twilight.source523.npc-pack-input.v1":return "" if value.get("declared_source_archive_sha256")==Catalog.SOURCE_SHA256 else "NPC 팩 입력 출처 불일치"
	return "NPC 입력 증명 종류 미지원"

static func validate(value: Variant) -> String:
	if not value is Dictionary or value.get("version") != 1: return "상점 저장 버전 오류"
	if value.has("frozen_exchange"):
		var exchange_error: String = preload("res://scripts/exchange/frozen_exchange.gd").validate_state(value.frozen_exchange)
		if not exchange_error.is_empty(): return exchange_error
	if value.has("ticket_redemption"):
		var ticket_error: String=InventoryTickets.validate_state(value.ticket_redemption)
		if not ticket_error.is_empty():return ticket_error
	if value.has("policy_sha256") and (not value.policy_sha256 is String or (not value.policy_sha256.is_empty() and (value.policy_sha256.length()!=64 or not value.policy_sha256.is_valid_hex_number(false)))):return "상점 저장 정책 해시 오류"
	if value.has("npc_rule_hashes"):
		if not value.npc_rule_hashes is Dictionary:return "NPC 자체 규칙 저장 형식 오류"
		for id: Variant in value.npc_rule_hashes:
			var hash_value: Variant=value.npc_rule_hashes[id]
			if not id is String or not id.is_valid_int() or int(id)<1 or str(int(id))!=id or not hash_value is String or hash_value.length()!=64 or not hash_value.is_valid_hex_number(false):return "NPC 자체 규칙 저장 해시 오류"
	if value.has("npc_reset_rule_hashes"):
		if not value.npc_reset_rule_hashes is Dictionary:return "NPC 초기화 저장 형식 오류"
		for key: Variant in value.npc_reset_rule_hashes:
			var identity: Variant=value.npc_reset_rule_hashes[key]
			if not key is String or not key.begins_with("merchant:") or key.length()>256 or not identity is String or identity.length()!=64 or not identity.is_valid_hex_number(false):return "NPC 초기화 저장 해시 오류"
	for key: String in ["revision","next_order","clock_highwater"]:
		if not integer(value.get(key)): return "상점 저장 정수 오류: " + key
	if int(value.next_order) < 1: return "상점 주문 번호 오류"
	for key: String in ["orders","purchases","cumulative"]:
		if not value.get(key) is Dictionary: return "상점 저장 항목 오류: " + key
	var highest: int = 0
	for id: Variant in value.orders:
		if not id is String or not id.is_valid_int() or str(int(id)) != id or int(id) < 1: return "상점 주문 ID 오류"
		highest = maxi(highest, int(id))
		var order: Variant = value.orders[id]
		if not order is Dictionary or order.get("status") not in ["pending","claimed"]: return "상점 주문 상태 오류"
		for key: String in ["offer_id","quantity","paid_at","claimed_at"]:
			if not integer(order.get(key)): return "상점 주문 수치 오류"
		if int(order.quantity) < 1 or order.get("kind") not in ["market","merchant"]: return "상점 주문 종류 오류"
		# NPC quantities are bounded by exact integer validation above. Only
		# MarketPurchase has a separate batch limit.
		if order.kind=="market" and int(order.quantity)>1000:return "상점 주문 종류 오류"
		for key: String in ["npc_rules_sha256","npc_pack_sha256","npc_reset_identity"]:
			if order.has(key) and (not order[key] is String or order[key].length()!=64 or not order[key].is_valid_hex_number(false)):return "NPC 주문 출처 해시 오류"
		if not order.get("pack_sha256") is String or order.pack_sha256.length() != 64 or not order.pack_sha256.is_valid_hex_number(false): return "상점 주문 원본 해시 오류"
		if order.has("source_input_identity"):
			var input_error: String=input_identity_problem(order.source_input_identity,str(order.pack_sha256))
			if not input_error.is_empty():return input_error
		if order.has("source_npc_input_identity"):
			if order.get("kind")!="merchant" or not integer(order.get("npc_merchant_id")) or int(order.npc_merchant_id)<1:return "NPC 주문의 상인 정체 누락"
			var npc_input_error: String=npc_input_identity_problem(order.source_npc_input_identity,str(order.get("npc_pack_sha256","")),str(order.pack_sha256))
			if not npc_input_error.is_empty():return npc_input_error
		if order.has("received_physical_ids"):
			if not order.received_physical_ids is Array:return "상점 수령 개체 목록 형식 오류"
			var seen: Dictionary={}
			for physical_id: Variant in order.received_physical_ids:
				if not physical_id is String or physical_id.is_empty() or seen.has(physical_id):return "상점 수령 개체 식별 오류"
				seen[physical_id]=true
		if not order.get("goods") is Array or order.goods.is_empty() or not order.get("payment") is Dictionary: return "상점 주문 지급·결제 오류"
		for grant: Variant in order.goods + [order.payment]:
			if not grant is Dictionary: return "상점 주문 재화 오류"
			for key: String in ["unit_id","class_id","amount"]:
				if not integer(grant.get(key)): return "상점 주문 재화 수치 오류"
			if int(grant.amount) < 1: return "상점 주문 수량 오류"
		if order.status == "pending" and int(order.claimed_at) != 0: return "미수령 주문의 수령 시각 오류"
		if order.status == "claimed" and int(order.claimed_at) < int(order.paid_at): return "상점 주문 시각 오류"
	if int(value.next_order) <= highest: return "상점 주문 번호 재사용 오류"
	for key: Variant in value.purchases:
		if not key is String or not value.purchases[key] is Array: return "상점 구매 이력 오류"
		for entry: Variant in value.purchases[key]:
			if not entry is Dictionary or not integer(entry.get("at")) or not integer(entry.get("quantity")) or int(entry.quantity) < 1: return "상점 구매 이력 수량 오류"
	for key: Variant in value.cumulative:
		var event: Variant = value.cumulative[key]
		if not key is String or not event is Dictionary or not event.get("days") is Dictionary or not event.get("claims") is Dictionary: return "누적 보상 저장 오류"
		for day: Variant in event.days:
			if not day is String or event.days[day] != true: return "누적 보상 활성화 오류"
		for claim: Variant in event.claims:
			if not claim is String or event.claims[claim] != true: return "누적 보상 수령 오류"
	return ""

func configure(host: Node) -> void:
	world = host
	# This currency uses the real inventory/save path, never a parallel wallet.
	for name: String in INTANGIBLE_BINDINGS.values():
		if not world._find_catalog_item_record(name).is_empty(): continue
		# The shared wallet shape carries the original intangible identity.
		var record: Dictionary = preload("res://scripts/loot/currency_drops.gd").wallet_record(name, "보유 재화")
		if record.is_empty(): continue
		world.item_db.append(record.duplicate(true))
		world.catalog_db["아이템"].append(record)
	world._index_item_weights()
	var source_start: int = BOOT_LOG.begin("shop_model")
	var configured_source=Catalog.session()
	BOOT_LOG.end("shop_model", source_start, {"available":configured_source.available()})
	if configured_source.available():
		bind_source(configured_source, true)

## Releases the original shop model until it is used again (no caller keeps
## it released by default; see `catalog`).
func release_catalog() -> void:
	if _busy or _catalog == null: return
	_buy_rows.clear()
	_catalog = null
	_catalog_released = true
	Catalog.release()

func bind_source(source, during_boot: bool = false) -> void:
	if catalog == source and not _bindings.is_empty(): return
	catalog = source
	_bindings.clear()
	legacy_powder_key = ""
	legacy_material_keys.clear()
	legacy_restoration_keys.clear()
	if catalog == null or not catalog.available(): return
	for row: Dictionary in world.catalog_db.get("아이템", []):
		var raw_id: String = str(row.get("sourceId", ""))
		if row.get("source") != "inven" or not raw_id.is_valid_int(): continue
		var id: int = int(raw_id)
		var original: Dictionary = catalog.record("ItemClass", id)
		if original.is_empty() or catalog.label(int(original.DescID)) != str(row.get("name", "")): continue
		var key: String = "4:%d" % id
		if _bindings.has(key): _bindings[key] = {}; continue
		# The catalog row itself, not a deep copy: ~30,000 rows were copied
		# whole on every bind (100+ MB). Bindings only read it; an item made
		# from it still gets its own copy (_grant).
		_bindings[key] = {"name":str(row.name),"record":row}
	for id: int in ITEM_BINDINGS:
		var name: String = ITEM_BINDINGS[id]
		var original: Dictionary = catalog.record("ItemClass", id)
		if original.is_empty() or catalog.label(int(original.DescID)) != name: continue
		var row: Dictionary = world._find_catalog_item_record(name)
		if not row.is_empty(): _bindings["4:%d" % id] = {"name":name,"record":row.duplicate(true)}
	for id: int in INTANGIBLE_BINDINGS:
		if catalog.record("IntangibleItemClass", id).is_empty(): continue
		var name: String = INTANGIBLE_BINDINGS[id]
		_bindings["34:%d" % id] = {"name":name,"record":world._find_catalog_item_record(name).duplicate(true)}
	_bindings["4:26"] = {"gold":true,"name":"아데나"}
	_bindings.merge(NpcConsumables.install(world,catalog))
	var books_started: int = BOOT_LOG.begin("shop_skill_bind") if during_boot else 0
	var book_scope = CashPackages._install_lookup(world,catalog)
	var books: Dictionary = SkillBooks.install(world,catalog,book_scope)
	if book_scope != null: book_scope.close()
	_bindings.merge(books)
	if during_boot: BOOT_LOG.end("shop_skill_bind", books_started, {"rows":books.size()})
	if during_boot and catalog.get_script() == Catalog:
		# Only warm the names that the following synchronous installers ask
		# for. Ammo's source parser already memoizes this verified table.
		var wanted: Dictionary = {}
		for spec: Dictionary in preload("res://scripts/shop/source523_ammo.gd")._items().values():
			wanted[str(spec.name)] = true
		for id: int in Restoration.ITEM_IDS:
			var item: Dictionary = catalog.record("ItemClass",id)
			var label: String = catalog.label(int(item.get("DescID",0)))
			if not label.is_empty(): wanted[label] = true
		preload("res://scripts/shop/source523_catalog_batch.gd").prime(world,wanted)
	_bindings.merge(preload("res://scripts/shop/source523_wisdom.gd").install(world,catalog))
	var ammo: Dictionary=preload("res://scripts/shop/source523_ammo.gd").install(world,catalog)
	_bindings.merge(ammo)
	if world.get("carried_weight")!=null:
		for binding: Dictionary in ammo.values():world.carried_weight.register(binding.record)
	_bindings.merge(Restoration.install(world,catalog))
	var boxes_started: int = BOOT_LOG.begin("shop_cash_bind") if during_boot else 0
	var box_stats: Dictionary = {}
	var boxes: Dictionary = CashPackages.install(world,catalog,box_stats)
	_bindings.merge(boxes)
	if during_boot:
		box_stats["rows"] = boxes.size()
		BOOT_LOG.end("shop_cash_bind", boxes_started, box_stats)
	var tickets_started: int = BOOT_LOG.begin("shop_ticket_bind") if during_boot else 0
	inventory_tickets.configure(self)
	_bindings.merge(inventory_tickets.install())
	_bind_advanced_powder()
	_bind_shared_material_stacks()
	_bind_shared_restoration_stacks()
	if during_boot: BOOT_LOG.end("shop_ticket_bind", tickets_started)
	var npc_started: int = BOOT_LOG.begin("shop_npc_bind") if during_boot else 0
	npc_definitions.configure(catalog)
	_bindings.merge(_clan_merchant_goods())
	if during_boot: BOOT_LOG.end("shop_npc_bind", npc_started)
	if not catalog.record("ItemClass", DragonJade.ITEM).is_empty(): _bindings.merge(DragonJade.bindings(), true)
	# A box the removal emptied (user decision 2026-12-08) is not sold through
	# any other binding of its ItemClass either (e.g. its Inven name row).
	for emptied: int in CashPackages.BOX_REMOVED.EMPTIED_BOXES:
		_bindings.erase("4:%d" % emptied)
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--source523-shop-policy="): continue
		var expected: String = ""
		for option: String in OS.get_cmdline_user_args():
			if option.begins_with("--source523-shop-policy-sha256="): expected = option.trim_prefix("--source523-shop-policy-sha256=")
		var loaded: Dictionary = load_policy(arg.trim_prefix("--source523-shop-policy="), expected)
		if not loaded.ok: problem = str(loaded.reason)

## 혈맹 상인 goods with no inventory owner yet (user report 2026-11-30: 17
## rows of 기란 혈맹 상인 린 gave nothing usable). Their original 523 boxes
## (ItemBonus LuckyBagClassID -> LuckyBagEntityView: 상급 변신·마법인형 카드
## 상자, 힘·민첩·지식의 룬 (각인) 상자) open through source523_cash_packages as
## the BM shop boxes do; the original box rows are TestItem rows that only the
## clan shop sells, so they are admitted here by that sale (TWILIGHT 근사).
## A box whose contents are siege-zone items (CannotUseOutOfSiegeZone, e.g.
## 트루타겟 석판) stays unbound: TWILIGHT has no siege. A 변신·마법인형 제작
## 코인 row pays into the coin wallet (patch523_item_inventory.coin_wallet).
const CLAN_GOODS_COIN: String = "clan_merchant_coin"
const CLAN_GOODS_BOX: String = "clan_merchant_box"
func _clan_merchant_goods() -> Dictionary:
	var out: Dictionary = {}
	if npc_definitions.loaded_sha256.is_empty() or not CashPackages.available(): return out
	var waived: Dictionary = npc_definitions.merchant_ids_matching_label(clan_conditions_waived)
	if waived.is_empty(): return out
	var goods: Array = catalog.merchant_goods_matching(waived) if catalog.get_script() == Catalog else catalog.rows("MerchantGoods")
	var seen: Dictionary = {}
	var lookup = null
	for row: Dictionary in goods:
		if int(row.get("DialogActionTypeID", 0)) != 1: continue
		if not waived.has(int(row.get("MerchantsID", 0))): continue
		var id: int = int(row.get("ItemClassID", 0))
		var key: String = "4:%d" % id
		if _bindings.has(key) or out.has(key) or RETIRED_ITEMS.item(id): continue
		var coin: String = preload("res://scripts/loot/patch523_item_inventory.gd").coin_wallet(id)
		if not coin.is_empty():
			var wallet: Dictionary = world._find_catalog_item_record(coin)
			if not wallet.is_empty(): out[key] = {"name":coin, "record":wallet.duplicate(true), CLAN_GOODS_COIN:id}
			continue
		var spec: Dictionary = CashPackages.definition(id)
		if spec.get("kind") != "bag" or not _native_supply_binding(id, 1).is_empty(): continue
		var siege: bool = false
		for entry: Dictionary in spec.entries:
			if CashPackages.bonus_values(int(entry.item_class_id)).has("CannotUseOutOfSiegeZone"): siege = true
		if siege: continue
		if lookup == null: lookup = CashPackages._install_lookup(world, catalog)
		CashPackages._walk(world, id, seen, 0, lookup)
		var box: Dictionary = CashPackages._resolve(world, id, false, lookup)
		if box.get("kind") == "box": out[key] = {"name":str(box.name), "record":box.record.duplicate(true), CLAN_GOODS_BOX:id}
	if lookup != null: lookup.close()
	if not out.is_empty(): world._index_item_weights()
	return out

func _bind_advanced_powder() -> void:
	var owned: Dictionary = _bindings.get("4:117544", {}).get("record", {})
	if owned.get("source") != "inven" or owned.get("sourceId") != "117544" or owned.get("sourceUrl") != "https://lineagem.inven.co.kr/db/item/117544" or owned.get("slot") != "material": return
	if not world.has_method("_catalog_item_from_source_id"): return
	var item: Dictionary = catalog.record("ItemClass", 117544)
	var name_value: String = catalog.label(int(item.get("IdentifiedDescID", 0)))
	if name_value.is_empty() or owned.get("name") != name_value or world.catalog_item_variant_count.get(name_value, 0) != 1: return
	var native: Dictionary = _native_supply_binding(117544, 1)
	if native.get("name") != name_value + " · 원본#117544": return
	legacy_powder_key = name_value
	# New purchases and payments use the normal receipt routes. The former
	# shop key still identifies old ownership when a save is loaded.
	_bindings.erase("4:117544")

func _bind_shared_material_stacks() -> void:
	if not world.has_method("_catalog_item_from_source_id"): return
	for id: int in preload("res://scripts/loot/patch523_item_inventory.gd").SHARED_SHOP_MATERIAL_IDS:
		var key: String = "4:%d" % id
		var old: Dictionary = _bindings.get(key, {}).get("record", {})
		if old.get("source") != "inven" or old.get("sourceId") != str(id) or old.get("slot") != "material": continue
		var name: String = str(old.get("name", ""))
		if name.is_empty() or world.catalog_item_variant_count.get(name, 0) != 1: continue
		var native: Dictionary = CashPackages.native_record(world, id)
		if native.get("name") != "%s · 원본#%d" % [name, id] or native.get("slot") != "material": continue
		legacy_material_keys[id] = name
		_bindings.erase(key)

## The old NPC's normal potion and the original physical potion use the
## same verified heal, dice and cooldown. The starter #233 has its own owner.
func _bind_shared_restoration_stacks() -> void:
	if not world.has_method("_catalog_item_from_source_id"): return
	var stack: Script = preload("res://scripts/loot/current523_native_stack.gd")
	for id: int in SHARED_RESTORATION:
		var key: String = "4:%d" % id
		var old: Dictionary = _bindings.get(key,{}).get("record",{})
		if old.get("source") != "twilight-shop523-restoration" or old.get("source523_shop_item_id") != id \
				or old.get("source_item_class_id") != id or old.get("source_bless_raw") != 1: continue
		var name: String = str(old.get("name",""))
		# Restoration.install can add the shop-only row after the source ID
		# index was built. The bound row identifies it even in that first boot.
		if name.is_empty() or world.catalog_item_variant_count.get(name,0) > 1: continue
		var record: Dictionary = CashPackages.native_record(world,id)
		if record.get("name") != "%s · 원본#%d" % [name,id] or not stack.restoration_metadata(record).get("ok",false) \
				or world.item_life523.has_life_row(record): continue
		legacy_restoration_keys[id] = name
		_bindings.erase(key)

func restoration_stock_count(id: int, inventory: Dictionary) -> int:
	var legacy_name: String = str(legacy_restoration_keys.get(id,""))
	if legacy_name.is_empty(): return 0
	var original_name: String = "%s · 원본#%d" % [legacy_name,id]
	return int(inventory.get(original_name,0)) + int(inventory.get(legacy_name,0))

## Reconcile an older aggregate only when the original shop bound that exact
## name and item ID. Existing physical ownership, locks or enhancement markers
## require their corresponding owners instead of a name-key translation.
func reconcile_material_stacks() -> bool:
	var stock: Script = preload("res://scripts/loot/current523_native_stack.gd")
	if stock.busy or (legacy_material_keys.is_empty() and legacy_restoration_keys.is_empty()): return false
	var keys: Dictionary = legacy_material_keys.duplicate()
	keys.merge(legacy_restoration_keys)
	var bag: Dictionary = _stage_legacy_balances(world.inventory,world.item_instances,keys,stock)
	var depot: Dictionary = _stage_legacy_balances(world.warehouse.stacks,world.warehouse.instances,legacy_restoration_keys,stock,true)
	if bag.renamed.is_empty() and depot.renamed.is_empty(): return false
	var legacy: Script = preload("res://scripts/loot/legacy_item_migration523.gd")
	var old_slots: Array = world.quickslots
	var old_pages: Variant = world.ui_preferences.get("quickslot_pages")
	var slots: Array = legacy._rename_refs(old_slots,bag.renamed)
	var pages: Variant = legacy._rename_refs(old_pages,bag.renamed)
	var overrides: Dictionary = {"inventory":bag.counts,"item_instances":bag.instances}
	if not depot.renamed.is_empty(): overrides["warehouse"] = {"stacks":depot.counts,"instances":depot.instances}
	var restoration: bool = not depot.renamed.is_empty() \
		or legacy_restoration_keys.values().any(func(key: Variant) -> bool: return bag.renamed.has(key))
	if restoration:
		# The normal save reads the player's quickslots directly. Include the
		# remap in the same write and restore those references on failure.
		world.quickslots = slots
		if old_pages != null: world.ui_preferences.quickslot_pages = pages
		if world._save_game(true,overrides) != OK:
			world.quickslots = old_slots
			if old_pages != null: world.ui_preferences.quickslot_pages = old_pages
			return false
	elif world._save_game(true,overrides,{},true) != OK: return false
	world.inventory = bag.counts
	world.item_instances = bag.instances
	world.warehouse.stacks = depot.counts
	world.warehouse.instances = depot.instances
	world.quickslots = slots
	if old_pages != null: world.ui_preferences.quickslot_pages = pages
	if not restoration: world._request_deferred_save()
	return true

func _stage_legacy_balances(counts: Dictionary, instances: Dictionary, keys: Dictionary, stock: Script, warehouse: bool = false) -> Dictionary:
	var renamed: Dictionary = {}
	for id: int in keys:
		var old: String = keys[id]
		var amount: Variant = counts.get(old, 0)
		if not integer(amount) or int(amount) <= 0 or int(amount) > LIMIT or world.enhancement_levels.has(old) or world._item_locked(old): continue
		var record: Dictionary = CashPackages.native_record(world, id)
		var name: String = str(record.get("name", ""))
		if name != "%s · 원본#%d" % [old, id] or world._item_locked(name): continue
		var original: Dictionary = preload("res://scripts/loot/patch523_monster_drops.gd").item_definition(record).get("original_item", {})
		if warehouse and original.get("IsStorable") != true: continue
		if int(amount) > int(original.get("MaxStackAmount", 0)): continue
		var before: Variant = counts.get(name, 0)
		var owner_limit: int = preload("res://scripts/warehouse/local_warehouse.gd").MAX_STORED if warehouse else LIMIT
		if not integer(before) or int(before) > owner_limit - int(amount) or instances.has(old): continue
		if instances.values().any(func(entry: Variant) -> bool: return entry is Dictionary and entry.get("name") == old): continue
		var locks: Dictionary = world.ui_preferences.get("item_locks", {})
		if locks.keys().any(func(ref: Variant) -> bool: return str(ref).begins_with(old + "@@@") and bool(locks[ref])): continue
		var granted: Dictionary = stock.stage_grant(record, int(amount), instances, {"kind":"source523_existing_shop_material", "item_class_id":id, "inventory_key":old}, true)
		if not granted.get("ok", false): continue
		if renamed.is_empty(): counts = counts.duplicate()
		counts.erase(old)
		counts[name] = int(before) + int(amount)
		instances = granted.item_instances
		renamed[old] = name
	return {"counts":counts,"instances":instances,"renamed":renamed}

func item_references(item_id: int) -> Dictionary:
	var source = catalog if catalog != null else Catalog.session()
	if not source.has_method("item_references"):
		return {"item_id":item_id,"unavailable":true,"reference_only":true,"can_purchase":false}
	return source.item_references(item_id)

func _source_item_identity(item_id: int) -> Dictionary:
	if catalog.has_method("item_identity"): return catalog.item_identity(item_id)
	# Preserve the existing contract for an older supplied catalog adapter.
	return {"item_class":catalog.record("ItemClass",item_id),"source_available":false,
		"reference_only":true,"can_activate":false}

func load_policy(path: String, expected_sha: String) -> Dictionary:
	if expected_sha.length()!=64 or not expected_sha.is_valid_hex_number(false) or not FileAccess.file_exists(path): return fail("상점 정책 파일의 해시 확인 실패")
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>1024*1024: return fail("상점 정책 파일 크기·접근 오류")
	var bytes := VerifiedBytes.read(file,1024*1024)
	if VerifiedBytes.sha256(bytes)!=expected_sha.to_lower(): return fail("상점 정책 파일의 해시 확인 실패")
	var parser:=JSON.new()
	if parser.parse(bytes.get_string_from_utf8())!=OK or not parser.data is Dictionary: return fail("상점 정책 JSON 오류")
	var policy: Dictionary=parser.data
	if policy.get("schema")!="twilight.source523.shop-policy.v1" or policy.get("pack_sha256")!=catalog.loaded_sha256: return fail("상점 정책의 원본 팩 불일치")
	var offset: Variant=policy.get("calendar_offset_minutes",DEFAULT_CALENDAR_OFFSET_MINUTES)
	if offset!=null and (not Catalog._integer(offset) or int(offset)<-840 or int(offset)>840): return fail("상점 정책의 시간 기준 오류")
	for key: String in ["server_context","period_reset_hour","merchant_prices"]:
		if not policy.get(key,{}) is Dictionary:return fail("상점 정책 항목 오류: "+key)
	var context: Dictionary=policy.get("server_context",{})
	if not context.is_empty() and (not integer(context.get("world_no")) or not context.get("region") is String or context.region.is_empty()):return fail("원본 서버 정책 형식 오류")
	var economy: Variant=policy.get("merchant_economy",Economy.defaults())
	if not economy is Dictionary:return fail("자체 NPC 가격 정책 형식 오류")
	var economic_error: String=Economy.validate(economy)
	if not economic_error.is_empty():return fail(economic_error)
	var npc_rules: Variant=policy.get("npc_local_rules",npc_definitions.rules)
	var npc_rule_error: String=NpcDefinitions.validate_rules(npc_rules)
	if not npc_rule_error.is_empty():return fail(npc_rule_error)
	var npc_reset_rules: Variant=policy.get("npc_reset_rules",npc_resets.rules)
	var npc_reset_error: String=NpcResets.validate(npc_reset_rules)
	if not npc_reset_error.is_empty():return fail(npc_reset_error)
	for id: Variant in policy.get("merchant_prices",{}):
		var profile: Variant=policy.merchant_prices[id]
		if not id is String or not id.is_valid_int() or catalog.merchant_offer(int(id)).is_empty() or not profile is Dictionary or profile.get("goods_sha256")!=merchant_signature(int(id)):return fail("NPC 정책의 원본 판매행 불일치")
		if profile.has("amount"):
			for key: String in ["amount","unit_id","class_id"]:
				if not integer(profile.get(key)):return fail("NPC 명시 가격 정책 오류")
			if not profile.get("origin") is String or profile.origin.is_empty():return fail("NPC 명시 가격의 출처 필요")
	if not policy.get("daily_purchase_ids",[]) is Array:return fail("일일 대상 상품 정책 오류")
	for id: Variant in policy.get("daily_purchase_ids",[]):
		if not integer(id) or catalog.market_offer(int(id)).is_empty(): return fail("일일 대상 상품 연결 오류")
	for key: Variant in policy.get("period_reset_hour",{}):
		if not key is String or key not in ["61","71","81","11311"] or not integer(policy.period_reset_hour[key]) or int(policy.period_reset_hour[key])>23:return fail("구매 한도 초기화 정책 오류")
	server_context=policy.get("server_context",{}).duplicate(true)
	calendar_offset_minutes=offset
	period_reset_hour=DEFAULT_PERIOD_RESET_HOUR.duplicate()
	period_reset_hour.merge(policy.get("period_reset_hour",{}),true)
	daily_purchase_ids.clear()
	for id: Variant in policy.get("daily_purchase_ids",[]):daily_purchase_ids.append(int(id))
	merchant_prices=policy.get("merchant_prices",{}).duplicate(true)
	merchant_economy=economy.duplicate(true)
	npc_definitions.rules=npc_rules.duplicate(true)
	npc_resets.rules=npc_reset_rules.duplicate(true)
	policy_sha256=expected_sha.to_lower()
	problem=""
	return {"ok":true}

func export_state() -> Dictionary:
	return state.duplicate(true)

func check_load(data: Dictionary) -> String:
	return validate(data.get(SAVE_KEY, fresh_state()))

func prepare_load(data: Dictionary, path: String, expected_sha: String) -> String:
	if data.has(SAVE_KEY) or not FileAccess.file_exists(path): return ""
	var backup: String = path + ".pre-source-shop-" + expected_sha
	if FileAccess.get_sha256(path) != expected_sha: return "상점 저장 이전 중 원본 변경 감지"
	if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(path, backup) != OK: return "상점 저장 이전 백업 실패 · 원본 보존"
	if FileAccess.get_sha256(backup) != expected_sha: return "상점 저장 이전 백업 해시 오류"
	return ""

func accept_load(data: Dictionary) -> void:
	state = data.get(SAVE_KEY, fresh_state()).duplicate(true)
	# Claim eligibility uses the order ID and status. Old receipt-to-order
	# links are accepted by validate() and omitted on the next regular save.
	for order: Dictionary in state.orders.values():
		order.erase("received_physical_ids")
	compact_history(state, int(Time.get_unix_time_from_system()))
	save_blocked = false

## Purchase limits look back at most one calendar month (day 61, week 71 /
## 11311, month 81) or count everything (lifetime 111).
const PURCHASE_LOOKBACK_SECONDS: int = 40 * 86400

## Drops what no rule reads any more (사용자 결정 2026-12-08 "기록 다 삭제";
## both lists grew with every purchase): claimed orders (only pending orders
## are listed or claimed; next_order stays above every kept id), and purchase
## rows older than any limit period, folded per counter into one row with
## their summed quantity at the newest of their times (a lifetime limit still
## counts every unit; no day/week/month bucket can contain a 40-day-old time).
## Returns the number of rows removed.
static func compact_history(value: Dictionary, now: int) -> int:
	var removed: int = 0
	var orders: Variant = value.get("orders")
	if orders is Dictionary:
		for id: Variant in (orders as Dictionary).keys():
			if orders[id] is Dictionary and orders[id].get("status") == "claimed":
				orders.erase(id); removed += 1
	var purchases: Variant = value.get("purchases")
	if not purchases is Dictionary: return removed
	var cutoff: int = maxi(now, int(value.get("clock_highwater", 0))) - PURCHASE_LOOKBACK_SECONDS
	for key: Variant in purchases:
		var rows: Variant = purchases[key]
		if not rows is Array: continue
		var kept: Array = []
		var old_quantity: int = 0
		var old_at: int = -1
		var old_rows: int = 0
		for row: Variant in rows:
			if row is Dictionary and (row.get("at") is int or row.get("at") is float) and int(row.at) < cutoff and (row.get("quantity") is int or row.get("quantity") is float):
				old_quantity += int(row.quantity); old_at = maxi(old_at, int(row.at)); old_rows += 1
			else:
				kept.append(row)
		if old_rows <= 1: continue
		kept.push_front({"at":old_at,"quantity":old_quantity})
		purchases[key] = kept
		removed += old_rows - 1
	return removed

func _now() -> int:
	if _busy and _transaction_time >= 0: return _transaction_time
	return int(test_clock.call()) if test_clock.is_valid() else int(Time.get_unix_time_from_system())

static func fail(message: String) -> Dictionary:
	return {"ok":false,"reason":message,"can_purchase":false}

func _ready_for_action(internal: bool = false) -> Dictionary:
	var ready: Dictionary=_check_action_state(internal)
	return _check_action_clock() if ready.ok else ready

func _check_action_state(internal: bool, preview_only: bool=false) -> Dictionary:
	if _busy and not internal: return fail("이전 상점 거래 처리 중입니다")
	if not str(world.get("patch523_owner_state_problem")).is_empty():return fail("공동 저장 결과 확인 필요 · 정상 저장을 다시 불러오세요")
	if not integer(world.gold): return fail("현재 재화 저장 수치가 유효하지 않습니다")
	if not preview_only:
		for amount: Variant in world.inventory.values():
			if not integer(amount): return fail("현재 인벤토리 저장 수치가 유효하지 않습니다")
	if not problem.is_empty():return fail(problem)
	if save_blocked or not validate(state).is_empty(): return fail("상점 저장 보호 중 · 정상 저장을 다시 불러오세요")
	if not str(state.get("policy_sha256", "")).is_empty() and str(state.policy_sha256)!=policy_sha256: return fail("구매·초기화 정책이 변경됐습니다 · 기존 정책으로 확인 필요")
	if catalog == null or not catalog.available(): return fail("검증된 원본 상점 팩이 필요합니다")
	return {"ok":true}

func _check_action_clock() -> Dictionary:
	if _now() < int(state.clock_highwater): return fail("시계 역행 감지 · 마지막 거래 시각 이후에 다시 시도하세요")
	return {"ok":true}

func _date(row: Dictionary) -> int:
	if row.is_empty(): return -1
	return int(Time.get_unix_time_from_datetime_dict({"year":int(row.Year),"month":int(row.Month),"day":int(row.Day),"hour":int(row.Hour),"minute":int(row.Minute),"second":0}))

func _window(start: Dictionary, end: Dictionary) -> Dictionary:
	var first: int = _date(start)
	var last: int = _date(end)
	if first < 0 or last <= first: return fail("판매 기간 연결 오류")
	var now: int = _now()
	if calendar_offset_minutes != null:
		now += int(calendar_offset_minutes) * 60
		return {"ok":true} if now >= first and now < last else fail("판매·행사 기간이 아닙니다")
	# With no source timezone contract, only a point far inside the common
	# interval can authorize a purchase. Near-boundary offers stay locked.
	if now < first - 172800 or now >= last + 172800: return fail("판매·행사 기간이 아닙니다")
	if now < first + 172800 or now >= last - 172800: return fail("원본 시간대 미확정 · 기간 경계 구매 대기")
	return {"ok":true}

## An explicit policy server context wins; otherwise the shared item server
## profile (declared card-collection context, else offline Korean world 1).
func effective_server_context() -> Dictionary:
	if server_context.has("world_no") and server_context.has("region"): return server_context
	var current: Dictionary = SERVER_PROFILE.profile(world)
	return {"region":str(current.ServiceRegionCode),"world_no":int(current.WorldNo),"origin":"twilight_offline_server_profile"}

## Whether ServerLimit set `id` names this server. The catalog's packed rows
## never change while its table is loaded, so each set is read once per server:
## opening the market asked for 576 offers and unpacked 102,660 rows of a few
## sets. Another catalog clears them; a caller's own rows (not packed) are read
## every time.
var _server_allowed: Dictionary = {}
func _server_set_allows(id: int, region: String, world_no: int) -> bool:
	var links: Variant = catalog.get("_links")
	var packed: bool = links is Dictionary and links.get("ServerLimit") is Dictionary and links.ServerLimit.get(str(id), []) is PackedInt32Array
	if not packed: return SERVER_PROFILE.rows_allow(catalog._related("ServerLimit", id), region, world_no)
	var key: String = "%d|%s|%d" % [id, region, world_no]
	if not _server_allowed.has(key): _server_allowed[key] = SERVER_PROFILE.rows_allow(catalog._related("ServerLimit", id), region, world_no)
	return _server_allowed[key]

func _server(sets: Array) -> Dictionary:
	if sets.is_empty(): return {"ok":true}
	var context: Dictionary = effective_server_context()
	for set: Variant in sets:
		# ServerLimitSetID 0 names no server set (no ServerLimit rows): unlimited,
		# as CumulativePurchase's 0 already reads (11 BM offers were refused).
		if int(set) == 0: continue
		if not _server_set_allows(int(set), str(context.region), int(context.world_no)): return fail("서버 조건 미충족 또는 미해석 서버세트")
	return {"ok":true}

func _period(unit: int, at: int, reset: int, offset: Variant = null) -> String:
	if unit == 111: return "lifetime"
	if offset == null: offset = calendar_offset_minutes
	if offset == null: return ""
	var day_seconds: int = 86400
	var shifted: int = at + int(offset) * 60 - reset * 3600
	var day: int = floori(float(shifted) / day_seconds)
	var date: Dictionary = Time.get_datetime_dict_from_unix_time(shifted)
	match unit:
		61: return str(day)
		71: return str(day - posmod(int(date.weekday) - 1, 7))
		11311: return str(day - posmod(int(date.weekday) - 3, 7))
		81: return "%04d-%02d" % [date.year,date.month]
	return ""

## The purchases the limit of `key` counts: this character's, and for 클래스
## 성별 변경 those of the account's other characters too.
func counted(key: String) -> Array:
	var own: Array = state.purchases.get(key, [])
	if key != str(GenderChange.PURCHASE): return own
	var others: Variant = world.get("gender_change_elsewhere")
	return own + others if others is Array else own

func _restrictions(id: int, rows: Array, quantity: int, counter_key: String = "") -> Dictionary:
	var castle: bool = counter_key.is_empty() and CastleShop.OFFERS.has(id)
	for row: Dictionary in rows:
		if castle and CastleShop.met(id,row): continue
		if counter_key.is_empty() and GenderChange.is_service_rule(id,row): continue
		if int(row.ValueUnitId) != 1: return fail("구매 제한의 값 단위 미해석")
		if int(row.MarketRestrictionTypeId) == 5:
			if int(world.level) < int(row.Value): return fail("구매 레벨이 부족합니다")
		elif int(row.MarketRestrictionTypeId) == 3:
			if int(row.DurationValue) != 1: return fail("구매 제한 기간 배수 미해석")
			var unit: int = int(row.DurationUnitId)
			# Converted cash offers use TWILIGHT's offline default (05:00 KST) unless
			# an explicit policy supplies the reset; other offers stay fail-closed.
			var cash: bool = counter_key.is_empty() and (CashMarket.listed(id) or id == GenderChange.PURCHASE)
			var reset: int = int(period_reset_hour.get(str(unit), CashMarket.RESET_HOUR if cash else 0))
			var offset: Variant = calendar_offset_minutes if calendar_offset_minutes != null or not cash else CashMarket.CALENDAR_OFFSET_MINUTES
			if castle:
				reset = CastleShop.RESET_HOUR
				offset = CashMarket.CALENDAR_OFFSET_MINUTES
			if unit != 111 and not period_reset_hour.has(str(unit)) and not cash and not castle: return fail("구매 한도 초기화 시각 미확정")
			var bucket: String = _period(unit, _now(), reset, offset)
			if bucket.is_empty(): return fail("구매 한도 시간 기준 미확정")
			var count: int = 0
			for purchase: Dictionary in counted(counter_key if not counter_key.is_empty() else str(id)):
				if _period(unit, int(purchase.at), reset, offset) == bucket: count += int(purchase.quantity)
			if count + quantity > int(row.Value): return fail("계정 구매 한도를 초과합니다")
		else:
			return fail("미해석 구매 제한 · 유형 %d" % int(row.MarketRestrictionTypeId))
	return {"ok":true}

func _token(unit: int, id: int, amount: int) -> Dictionary:
	return {"unit_id":unit,"class_id":id,"amount":amount}

func _resolve(token: Dictionary, giving: bool, inventory: Dictionary, gold: int, preview_only: bool=false) -> Dictionary:
	if int(token.unit_id)==4:
		if RETIRED_ITEMS.item(token.class_id):return fail(RETIRED_ITEMS.REASON)
		var original: Dictionary=catalog.record("ItemClass",int(token.class_id))
		var package: bool=giving and original.get("TestItem",false) and CashPackages.is_package(int(token.class_id))
		if original.is_empty() or (original.get("TestItem",false) and not package and not (giving and DragonJade.gives(int(token.class_id)))) or not Dummy.item_evidence(original).is_empty():return fail("미확인·시험·원본 더미 품목은 상점 지급·차감 연결에서 제외")
		if PERIOD.MAP.has(int(token.class_id)) or (giving and PERIOD.TARGETS.has(int(token.class_id))):
			var consolidated: Dictionary = _native_supply_binding(int(token.class_id),1)
			if consolidated.is_empty() or (not giving and consolidated.record.get("type")=="문양 재료"):
				return fail("기간 통합 품목의 상점 소유자 확인 필요 · 보유품과 주문 보존")
			if not giving: consolidated["native_debit"]=true
			return {"ok":true,"binding":consolidated}
	if int(token.unit_id) != 201:
		var binding: Dictionary = _bindings.get("%d:%d" % [int(token.unit_id),int(token.class_id)], {})
		# A 혈맹 상인 coin row only pays into the wallet; paying with the coin
		# keeps its earlier reading.
		if not giving and binding.has(CLAN_GOODS_COIN): binding = {}
		# A bound TWILIGHT name record that is exactly the sold 523 item (the
		# skill-book merchant's bridge book, a catalog twin, a stand-in) is
		# issued as that 523 item: one bag key "<name> · 원본#<id>" with the
		# supplier's receipt, never a second bare key (user report 2026-12-08).
		# Paying with it keeps its earlier reading.
		if giving and int(token.unit_id) == 4 and not binding.is_empty() and not binding.get("gold",false):
			var exact: Dictionary = _exact_native_goods(binding, int(token.class_id))
			if not exact.is_empty(): return {"ok":true,"binding":exact}
		if not binding.is_empty() and not binding.get("gold",false):
			var name: String=str(binding.get("name",""))
			var physical_output: bool=giving and not world._enhancement_kind_for_record(binding.get("record",{})).is_empty()
			if not physical_output and not preview_only:
				for value: Variant in world.item_instances.values():
					if value is Dictionary and value.get("name")==name:return fail("같은 보유 키의 물리 개체·소비 영수증 소유자 연결 필요 · 상점 잔량 보존")
		if binding.is_empty() and int(token.unit_id) == 4:
			# An original 523 item the game owns as a receipted physical stack
			# (e.g. 지구라트 주화, 고급 상점 주화, 시간 충전석): paid through its
			# receipts (current523_native_stack.stage_debit) or issued by the
			# shared 523 supplier, as the NPC 상점 already issued native books.
			var native: Dictionary = _native_supply_binding(int(token.class_id), 1)
			if native.get("symbol_material", false):
				# A water has no receipt to pay with. The supplier refuses more
				# than one stack at once: say so before anything is paid.
				if not giving: native = {}
				elif int(token.amount) > int(native.stack_limit): return fail("한 번에 %d개까지 구매할 수 있습니다" % int(native.stack_limit))
			if not native.is_empty() and not (not giving and native.get("native_equipment", false)):
				if not giving: native["native_debit"] = true
				return {"ok":true,"binding":native}
		return {"ok":true,"binding":binding} if not binding.is_empty() else fail("아이템·재화의 실제 인벤토리 연결 미확인")
	var currency: Dictionary = catalog.currency(int(token.class_id))
	if currency.is_empty(): return fail("재화 정의 누락")
	var candidates: Array = currency.for_give if giving else currency.sources
	if giving and candidates.size() != 1: return fail("재화 지급용 원천이 없거나 유일하지 않습니다")
	var funded: Array = []
	for source: Dictionary in candidates:
		if int(source.UnitID) not in [4,34]:
			if giving: return fail("재화 원천 단위 미해석")
			continue
		var resolved: Dictionary = _resolve(_token(int(source.UnitID),int(source.ClassID),int(token.amount)), giving, inventory, gold, preview_only)
		if not resolved.ok:
			if giving: return resolved
			continue
		var binding: Dictionary = resolved.binding
		var balance: int = gold if binding.get("gold", false) else int(inventory.get(str(binding.name), 0))
		if giving: return resolved
		if balance > 0: funded.append({"binding":binding,"balance":balance})
	if funded.size() > 1: return fail("여러 재화 원천의 소모 우선순위 미확정")
	if funded.is_empty() or int(funded[0].balance) < int(token.amount): return fail("구매 재화가 부족합니다")
	return {"ok":true,"binding":funded[0].binding}

func _products(offer: Dictionary, quantity: int) -> Dictionary:
	var goods: Array = []
	var draws: Array = []
	var source_items: Dictionary = {}
	var cash: bool = CashMarket.listed(int(offer.purchase.get("ID", 0)))
	for link: Dictionary in offer.products + offer.bonuses:
		var product: Dictionary = link.product.definition
		# User decision: diamonds inside a converted cash offer are not granted.
		if cash and CashMarket.strip(int(offer.purchase.ID), product): continue
		# The change itself is stored by the paying save (_purchase), not given.
		if GenderChange.is_service(int(offer.purchase.get("ID", 0)), product): continue
		if product.is_empty() or not link.product.additional.is_empty() or product.get("ClassChangeDiscount", false): return fail("지급 상품의 추가 조건 미해석")
		var multiplied: Dictionary = Catalog._checked_product([product.get("Amount", -1), quantity])
		if not multiplied.ok or int(multiplied.value) < 1: return fail("상품 지급 수량 오류")
		var token: Dictionary = _token(int(product.UnitID),int(product.ClassID),int(multiplied.value))
		# A TestItem 드래곤의 다이아몬드 (각인) is delivered as the kept item, as
		# the boxes and every other grant do; the checks below ask about that one.
		if int(token.unit_id) == 4: token.class_id = int(MARKET.BOX_REMOVED.KEPT_SUBSTITUTES.get(int(token.class_id), token.class_id))
		if int(token.unit_id) == DRAW_UNIT:
			# Original draw offer (GotChaClassID pool): drawn at purchase.
			draws.append({"product_id":int(product.ID),"pool_id":int(token.class_id),"count":int(token.amount)})
			goods.append(token)
			continue
		if int(token.unit_id) == 4:
			var identity: Dictionary = _source_item_identity(int(token.class_id))
			# An original box (LuckyBag/SelectReward/draw pack) of any BM offer
			# opens through source523_cash_packages; its internal name carries the
			# client's BM deletion note, which offline TWILIGHT keeps.
			var package: bool = CashPackages.is_package(int(token.class_id)) and _bindings.has("4:%d" % int(token.class_id))
			# The live 용옥 offer sells a row marked TestItem (dragon_jade523.gd).
			var jade: bool = DragonJade.gives(int(token.class_id), int(offer.purchase.get("ID", 0)))
			if identity.get("excluded") == true and not package and not jade: return fail("원본 아이템 선언으로 제외된 상품입니다")
			source_items[str(int(token.class_id))] = identity
			var item: Dictionary = catalog.record("ItemClass", int(token.class_id))
			var original_name: String = str(item.get("Name", ""))
			# A native 523 item (no other binding) is admitted by the 523 supplier
			# only with a resolved lifetime; its name note is no refusal of its own.
			var native_goods: bool = not package and not _bindings.has("4:%d" % int(token.class_id)) and not _native_supply_binding(int(token.class_id), 1).is_empty()
			if (item.get("TestItem", false) and not package and not jade) or (not package and not native_goods and (original_name.contains("삭제") or original_name.contains("기간") or original_name.contains("이벤트"))):
				return fail("테스트·기간제 상품의 사용·만료 조건 미확인")
		var resolved: Dictionary = _resolve(token, true, world.inventory, int(world.gold))
		if not resolved.ok: return resolved
		# Currency tokens keep their original Unit and Currency ID. Resolve the
		# one source ItemClass again at claim rather than debiting by that ID.
		if resolved.binding.get("native_supply") == true and (int(token.unit_id)==4 or not PERIOD.TARGETS.has(int(resolved.binding.get("record",{}).get("source_item_class_id",0)))):
			token["native_supply"] = true
			token["bless_raw"] = 1
		goods.append(token)
	if goods.is_empty(): return fail("지급 상품이 없습니다")
	var result: Dictionary = {"ok":true,"goods":goods,"source_items":source_items}
	if not draws.is_empty():
		_named_bonus_draw(str(offer.get("name", "")), draws, quantity)
		var plan: Dictionary = inventory_tickets.market_draw_quote(draws)
		if not plan.ok: return plan
		result["draw"] = plan
	return result

## "… 뽑기 11회" lists one pool product of Amount 10: the client's 11th card
## has no product row (TWILIGHT 근사: one more draw from the same original
## pool and weights, so the count matches the offer's own name). It is the
## draw's bonus card ("bonus": true), as a 10-card 뽑기팩's 11th from the bag:
## the result window deals it into BM_Gacha's bonus cell Card_10 beside the
## ten, in one reveal (user 523.1719: the shop's 11th came on a second page,
## "10개 돌리고 닫고 1개 더").
static func _named_bonus_draw(name: String, draws: Array, quantity: int) -> void:
	var found: RegExMatch = RegEx.create_from_string("(\\d+)회").search(name)
	if found == null or draws.size() != 1: return
	var named: int = int(found.get_string(1)) * quantity
	if named - int(draws[0].count) != quantity: return
	draws.append({"product_id":int(draws[0].product_id),"pool_id":int(draws[0].pool_id),"count":quantity,"twilight_named_bonus":true,"bonus":true})

## Whether this game's server may list market offer `id`: a converted cash
## offer always; another offer when its original server sets name the offline
## server profile (offers of other servers are not shown by the client either).
## Package tab rows are all sold (user decision 2026-12-10,
## MARKET.PACKAGE_SELL_ALL_USER_DECISION_20261210): no period or server rule.
## Other offers list only inside their original sale window (the same _window
## the purchase checks), so an ended offer no longer lists (2026-12-10).
func served_here(id: int) -> bool:
	if CashMarket.HIDDEN_UNBUYABLE.has(id):return false
	if catalog != null and catalog.available() and catalog.market_offer_retired(id):return false
	if CashMarket.listed(id): return true
	if catalog == null or not catalog.available(): return true
	if MARKET.package_offer(id): return true
	if not _server(catalog.market_server_limit_sets(id)).ok: return false
	var purchase: Dictionary = catalog.record("MarketPurchase_Korean", id)
	if purchase.is_empty(): return false
	return _window(catalog.record("DateTimes_Korean", int(purchase.get("EffectiveFromId", 0))), catalog.record("DateTimes_Korean", int(purchase.get("EffectiveToId", 0)))).ok

## [from, until): how long served_here keeps its answers for all of `ids`
## around now. Only a sale window's edge (_window) changes them by itself.
func served_span(ids: Array) -> Array[int]:
	var now: int = _now()
	var span: Array[int] = [-(1 << 62), 1 << 62]
	for id: int in ids:
		if CashMarket.listed(id) or MARKET.package_offer(id): continue
		var purchase: Dictionary = catalog.record("MarketPurchase_Korean", id)
		if purchase.is_empty(): continue
		var first: int = _date(catalog.record("DateTimes_Korean", int(purchase.get("EffectiveFromId", 0))))
		var last: int = _date(catalog.record("DateTimes_Korean", int(purchase.get("EffectiveToId", 0))))
		if first < 0 or last <= first: continue
		var edges: Array[int] = [first - 172800, first + 172800, last - 172800, last + 172800]
		if calendar_offset_minutes != null: edges = [first - int(calendar_offset_minutes) * 60, last - int(calendar_offset_minutes) * 60]
		for edge: int in edges:
			if edge <= now: span[0] = maxi(span[0], edge)
			else: span[1] = mini(span[1], edge)
	return span

func quote(id: int, quantity: int = 1) -> Dictionary:
	return _quote(id, quantity, false)

func _quote(id: int, quantity: int, internal: bool) -> Dictionary:
	var ready: Dictionary = _ready_for_action(internal)
	if not ready.ok: return ready
	var offer: Dictionary = catalog.market_offer(id)
	# Package tab (user decision 2026-12-10 "패키지는 다 판매해."): every
	# displayed row, OnSale=false included, with no period or server rule.
	var package: bool = MARKET.package_offer(id)
	if offer.is_empty() or (offer.purchase.get("OnSale") != true and not package) or offer.displays.is_empty(): return fail("현재 판매·진열 중인 상품이 아닙니다")
	if catalog.market_offer_retired(id):return fail(RETIRED_ITEMS.REASON)
	var castle: String = CastleShop.refusal(world,id)
	if not castle.is_empty(): return fail(castle)
	# Converted cash offers (user decision: all of them) are sold in TWILIGHT's
	# single offline world regardless of the original store server group/period.
	var cash: bool = CashMarket.listed(id)
	if not cash and not package:
		var window: Dictionary = _window(offer.effective_from, offer.effective_to)
		if not window.ok: return window
		var sets: Array = []
		for row: Dictionary in offer.server_limits: sets.append(int(row.ServerLimitSetID))
		var server: Dictionary = _server(sets)
		if not server.ok: return server
	var restrictions: Dictionary = _restrictions(id, catalog.market_purchase_restrictions(offer), quantity)
	if not restrictions.ok: return restrictions
	if id == GenderChange.PURCHASE:
		var refusal: String = GenderChange.refusal(world)
		if not refusal.is_empty(): return fail(refusal)
	var price: Dictionary = catalog.payment_quote(id, quantity)
	if not price.get("ok", false) or int(price.get("total", 0)) <= 0: return fail(str(price.get("reason", "외부 결제·쿠폰 상품은 구매할 수 없습니다")))
	var payment: Dictionary = _token(int(price.unit_id),int(price.class_id),int(price.total))
	var debit: Dictionary = _resolve(payment, false, world.inventory, int(world.gold))
	if not debit.ok: return debit
	var binding: Dictionary = debit.binding
	if binding.get("gold", false):
		if int(world.gold) < int(payment.amount): return fail("구매 아데나가 부족합니다")
	else:
		if int(world.inventory.get(str(binding.name), 0)) < int(payment.amount): return fail("구매 재화가 부족합니다")
		if not world._enhancement_kind_for_record(binding.get("record", {})).is_empty(): return fail("장비 개체를 결제 재료로 사용할 수 없습니다")
		if world._item_locked(str(binding.name), ""): return fail("잠긴 결제 재료입니다")
	var goods: Dictionary = _products(offer, quantity)
	if not goods.ok: return goods
	return {"ok":true,"can_purchase":true,"offer_id":id,"quantity":quantity,"name":offer.name,"payment":payment,"payment_binding":binding,"goods":goods.goods,"draw":goods.get("draw",{}),
		"source_reference":{"items":goods.source_items,"purchase":offer.purchase,"restrictions":offer.restrictions,"server_limits":offer.server_limits,"reference_only":true,"can_purchase":false}}

func _start() -> Dictionary:
	var ready: Dictionary = _ready_for_action()
	if not ready.ok: return ready
	_transaction_time = _now()
	_busy = true
	# Finish an existing map-save migration before staging a paid transaction.
	if not world.pending_map_save_record.is_empty() and world._save_game(true) != OK:
		_busy = false
		return fail("이전 저장 활성화 실패 · 구매하지 않았습니다")
	return {"ok":true}

func _commit(next: Dictionary, inventory: Dictionary, gold: int, instances: Dictionary, next_instance: int, extra: Dictionary = {}, durable: bool = false) -> Dictionary:
	if not integer(gold) or next_instance < 1 or next_instance > LIMIT:
		_busy = false
		return fail("거래 후 재화·장비 번호 범위 오류")
	next.clock_highwater = maxi(int(next.clock_highwater), _now())
	next.revision = int(next.revision) + 1
	next["policy_sha256"]=policy_sha256
	var error: String = validate(next)
	if not error.is_empty(): _busy = false; return fail(error)
	for key: String in extra:
		if key not in ["card_draw_fusion","consumable_state","original_skill_state","quest_state","source_visual_context"]:_busy=false;return fail("미지원 티켓 원자 저장 필드")
	var overrides: Dictionary={SAVE_KEY:next,"inventory":inventory,"gold":gold,"item_instances":instances,"next_item_instance_id":next_instance}
	overrides.merge(extra,false)
	var result: Error
	if extra.has("quest_state"):
		result = world.quest_item_provider.commit_held_save(world, overrides)
	elif (durable or extra.has("card_draw_fusion") or extra.has("source_visual_context")) and world.has_method("_save_game_durable"):
		# Report multi-item settlement and rolled cards only after the write.
		result = world._save_game_durable(true, overrides)
	else:
		result = world._save_game(true, overrides)
	if result != OK:
		# A response error may follow an atomic disk commit or map-pointer
		# write. Do not issue another purchase from stale live order balances.
		# A write that left the file as it was is no such case: the order is
		# refused, and the player goes on.
		_busy = false
		if world.has_method("failed_save_left_file_unchanged") and world.failed_save_left_file_unchanged():
			return fail("저장에 실패해 거래하지 않았습니다. 재화는 그대로입니다.")
		save_blocked=true
		return fail("상점 저장 응답 확인 필요 · 라이브 재화 보존, 정상 저장을 다시 불러온 뒤 거래하세요")
	state = next
	world.inventory = inventory
	world.gold = gold
	world.item_instances = instances
	world.next_item_instance_id = next_instance
	# A physical original ticket's use ledger was saved with the same commit.
	if extra.has("consumable_state"): world.consumable_service.import_state(extra.consumable_state)
	if extra.has("quest_state"): world.quest_service.item_grants = extra.quest_state.item_grants
	_busy = false
	return {"ok":true}

## Where a purchase is delivered: the order box (보관함, claimed later), the
## bag in the same atomic save (refused when the bag cannot take it, as an
## original NPC 상점 purchase), or the bag with the order box kept when the bag
## cannot take it yet.
enum Delivery {BOX, BAG, BAG_OR_BOX}
## MarketProduct UnitID 35 (Unit "GotChaClassID"): an original draw pool.
const DRAW_UNIT: int = 35

func buy(id: int, quantity: int = 1, delivery: int = Delivery.BOX) -> Dictionary:
	var prepared: Dictionary = quote(id, quantity)
	if not prepared.ok: return prepared
	var started: Dictionary = _start()
	if not started.ok: return started
	# _start can commit a migration. Re-read all authoritative values afterward.
	prepared = _quote(id, quantity, true)
	if not prepared.ok: _busy = false; return prepared
	return _purchase(prepared, "market", str(id), delivery)

## 클래스 성별 변경 to sex `gender`: the 다이아, the month's count, the points and
## the character's new sex are one save; a refused save leaves all of them.
func buy_gender_change(gender: int) -> Dictionary:
	var prepared: Dictionary = quote(GenderChange.PURCHASE, 1)
	if not prepared.ok: return prepared
	if gender != GenderChange.other(world): return fail(GenderChange.failed())
	var started: Dictionary = _start()
	if not started.ok: return started
	prepared = _quote(GenderChange.PURCHASE, 1, true)
	if not prepared.ok: _busy = false; return prepared
	var from: int = int(world.source_gender_id)
	if not GenderChange.begin(str(world.CHARACTER_ACCOUNT.session.get("id", "")), from, gender): _busy = false; return fail(GenderChange.failed())
	prepared["gender_id"] = gender
	var result: Dictionary = _purchase(prepared, "market", str(GenderChange.PURCHASE), Delivery.BAG)
	GenderChange.end()
	if result.ok: world.source_gender_id = gender
	return result

func _append_order(next: Dictionary, prepared: Dictionary, kind: String, counter_key: String) -> Dictionary:
	var id: int=int(prepared.offer_id)
	var quantity: int=int(prepared.quantity)
	var order_id: String = str(int(next.next_order))
	next.next_order = int(next.next_order) + 1
	next.orders[order_id] = {"kind":kind,"display_name":str(prepared.name),"offer_id":id,"quantity":quantity,"status":"pending","paid_at":_now(),"claimed_at":0,"payment":prepared.payment.duplicate(true),"goods":prepared.goods.duplicate(true),"pack_sha256":catalog.loaded_sha256}
	var input: Variant=catalog.get("model_input_identity")
	if input is Dictionary and not input.is_empty():
		var input_error: String=input_identity_problem(input,str(catalog.loaded_sha256))
		if not input_error.is_empty():_busy=false;return fail(input_error)
		next.orders[order_id]["source_input_identity"]=input.duplicate(true)
	if prepared.has("npc_rules_sha256"):
		if not next.has("npc_rule_hashes"):next["npc_rule_hashes"]={}
		next.npc_rule_hashes[str(int(prepared.npc_merchant_id))]=str(prepared.npc_rules_sha256)
		next.orders[order_id]["npc_rules_sha256"]=str(prepared.npc_rules_sha256)
		next.orders[order_id]["npc_pack_sha256"]=str(prepared.npc_pack_sha256)
		next.orders[order_id]["rule_origin"]=str(prepared.rule_origin)
		if prepared.has("source_npc_input_identity"):
			var npc_input_error: String=npc_input_identity_problem(prepared.source_npc_input_identity,str(prepared.npc_pack_sha256),str(catalog.loaded_sha256))
			if not npc_input_error.is_empty():_busy=false;return fail(npc_input_error)
			next.orders[order_id]["npc_merchant_id"]=int(prepared.npc_merchant_id)
			next.orders[order_id]["source_npc_input_identity"]=prepared.source_npc_input_identity.duplicate(true)
	if prepared.has("npc_reset_identity"):
		if not next.has("npc_reset_rule_hashes"):next["npc_reset_rule_hashes"]={}
		next.npc_reset_rule_hashes[counter_key]=str(prepared.npc_reset_identity)
		next.orders[order_id]["npc_reset_identity"]=str(prepared.npc_reset_identity)
	if not next.purchases.has(counter_key): next.purchases[counter_key] = []
	next.purchases[counter_key].append({"at":_now(),"quantity":quantity})
	return {"ok":true,"order_id":order_id}

## Original BuffCardDeck id (Goal.GoalClassID of GoalType 742). Only the 변신
## mission is counted (user decision 2026-12-22); four goals name 성물 (98).
const PASS_DRAW_DECK: Dictionary = {"변신":1}

func _purchase(prepared: Dictionary, kind: String, counter_key: String, delivery: int = Delivery.BOX) -> Dictionary:
	var id: int = int(prepared.offer_id)
	var quantity: int = int(prepared.quantity)
	if id == GenderChange.PURCHASE and kind == "market" and not prepared.has("gender_id"):
		_busy = false
		return fail("변경할 성별을 선택하세요")
	var inventory: Dictionary = world.inventory.duplicate(true)
	var gold: int = int(world.gold)
	var binding: Dictionary = prepared.payment_binding
	var paid_extra: Dictionary = {}
	var paid_instances: Variant = null
	if binding.get("gold", false): gold -= int(prepared.payment.amount)
	elif binding.get("native_debit") == true:
		var debit: Dictionary = native_debit(str(binding.name), int(prepared.payment.amount))
		if not debit.get("ok", false):
			_busy = false
			return fail(str(debit.get("reason", "원본 재화 차감 확인 필요")) + " · 구매하지 않았습니다")
		inventory = debit.overrides.inventory
		paid_instances = debit.overrides.item_instances
		paid_extra["consumable_state"] = debit.overrides.consumable_state
	else:
		var name: String = str(binding.name)
		inventory[name] = int(inventory.get(name, 0)) - int(prepared.payment.amount)
		if int(inventory[name]) == 0: inventory.erase(name)
	var next: Dictionary = export_state()
	var appended: Dictionary = _append_order(next,prepared,kind,counter_key)
	if not appended.ok:return appended
	var order_id: String = appended.order_id
	var instances: Dictionary = paid_instances if paid_instances is Dictionary else _staged_table()
	var next_instance: int = int(world.next_item_instance_id)
	var delivered: bool = false
	var granted_units: int=-1
	var plan: Dictionary = prepared.get("draw", {})
	var extra: Dictionary = paid_extra
	if prepared.has("gender_id"):
		extra["source_visual_context"] = {"snapshot":"base508","gender_id":int(prepared.gender_id),"active_card_options":world.source_card_visual_options.duplicate(true)}
	var drawn: Dictionary = {}
	# A draw is never left in the 보관함 (its result is drawn now, in this save).
	if not plan.is_empty() and delivery == Delivery.BOX: delivery = Delivery.BAG
	if delivery != Delivery.BOX:
		# The payment and the goods land in one save: the order is recorded
		# already received (the same record a 보관함 claim writes).
		var physical: Array = next.orders[order_id].goods.filter(func(token: Dictionary) -> bool: return int(token.unit_id) != DRAW_UNIT)
		# _grant writes counts and inserts new instance keys before its final
		# weight check. A rejected BAG_OR_BOX grant must commit ONLY the
		# paid snapshot, never those provisional goods or instance IDs.
		var may_defer: bool=delivery==Delivery.BAG_OR_BOX and plan.is_empty()
		var staged_bag: Dictionary=inventory.duplicate() if may_defer else inventory
		var staged_items: Dictionary=instances.duplicate() if may_defer else instances
		var granted: Dictionary = _grant(physical, staged_bag, gold, staged_items, next_instance, kind == "market") if not physical.is_empty() else {"ok":true,"inventory":inventory,"gold":gold,"instances":instances,"next_id":next_instance}
		if granted.ok and not plan.is_empty():
			drawn = inventory_tickets.market_draw(plan, granted.inventory, granted.instances)
			if not drawn.ok:
				_busy = false
				return fail(str(drawn.get("reason", "원본 뽑기 실패")) + " · 구매하지 않았습니다")
			granted.inventory = drawn.inventory
			granted.instances = drawn.item_instances
			next["ticket_redemption"] = drawn.ticket_state
			extra["card_draw_fusion"] = drawn.card_state
			# Drawn skill cards are staged in the live deck: this save keeps them.
			if drawn.has("skill_stage") and drawn.skill_stage.has("original_skill_state"): extra["original_skill_state"] = drawn.skill_stage.original_skill_state
		if granted.ok:
			if plan.is_empty():granted_units=int(granted.get("weight_units",-1))
			inventory = granted.inventory
			gold = int(granted.gold)
			instances = granted.instances
			next_instance = int(granted.next_id)
			next.orders[order_id].status = "claimed"
			next.orders[order_id].claimed_at = _now()
			if kind == "market": _activate_cumulative(next, id)
			delivered = true
		elif delivery == Delivery.BAG or not plan.is_empty():
			_busy = false
			if drawn.has("skill_stage"): world.skill_cards523.rollback_cards(drawn.skill_stage)
			return fail(str(granted.get("reason", "가방에 넣을 수 없습니다")).replace(" · 보관함 주문은 유지됩니다", "").replace(" · 보관함 주문 유지", "") + " · 구매하지 않았습니다")
	# 742 BuffCardLinmarketBuyAdena: a 상점 card draw paid in 아데나 counts for
	# the pass mission of its deck, in the same save as the purchase.
	var deck: int = int(PASS_DRAW_DECK.get(str(plan.get("category", "")), 0)) if kind == "market" and binding.get("gold", false) and not drawn.is_empty() else 0
	var pass_before: Dictionary = {}
	if deck > 0:
		pass_before = world.unconfirmed523.state.duplicate(true)
		world.unconfirmed523.record_event("card_buy_adena", {"source_id":deck,"amount":quantity,"event_id":"market:" + order_id})
	var result: Dictionary = _commit(next, inventory, gold, instances, next_instance, extra)
	if deck > 0 and not result.ok: world.unconfirmed523.state = pass_before
	if drawn.has("skill_stage"):
		if result.ok: world.skill_cards523.finish_cards(drawn.skill_stage)
		else: world.skill_cards523.rollback_cards(drawn.skill_stage)
	if result.ok:
		_publish_granted_weight(granted_units)
		result.merge({"order_id":order_id,"name":prepared.name,"quantity":quantity,"delivered":delivered,
			"reason":"구매 완료 · 가방에 넣었습니다" if delivered else "구매 완료 · 보관함에서 수령하세요"})
		if not drawn.is_empty():
			result["draw_results"] = drawn.results
			result["reason"] = "구매 완료 · " + inventory_tickets.market_draw_presented(plan, drawn, str(prepared.name))
	return result

func merchant_signature(id: int) -> String:
	var offer: Dictionary=catalog.merchant_offer(id)
	return JSON.stringify(offer.get("goods",{}),"",true,true).sha256_text()

func merchant_price(id: int) -> Dictionary:
	return _price_from_offer(id,catalog.merchant_offer(id))

func _price_from_offer(id: int, offer: Dictionary) -> Dictionary:
	if offer.is_empty():return fail("NPC 판매행 없음")
	var profile: Variant=merchant_prices.get(str(id),{})
	if not profile is Dictionary:return fail("NPC 가격 정책 형식 오류")
	if not profile.is_empty() and profile.get("goods_sha256")!=merchant_signature(id):return fail("NPC 정책의 원본 판매행 불일치")
	# User decision 2026-12-09: only original merchants placed on a town NPC
	# sell (71 MerchantGoods merchants have no EarthObjectUnit link), and the
	# price is always the original Cost × Percentage / 100; a policy file's
	# explicit amount no longer replaces it.
	if not merchant_has_npc(int(offer.goods.get("MerchantsID",0))):return fail("원본에 이 상품을 파는 NPC가 없습니다")
	var price: Dictionary=Economy.price(offer.item,offer.goods,merchant_economy)
	var source_currency: int=npc_definitions.currency_for(int(offer.goods.MerchantsID))
	if price.ok and source_currency>0 and not catalog.record("Currency",source_currency).is_empty():
		price.unit_id=201
		price.class_id=source_currency
		price.origin=str(price.origin)+" · 원본 NPC 재화"
		# User decision 2026-11-12: the price in a non-adena NPC currency is
		# the adena-based amount over that Currency's original ExchangeRate
		# (ClanCoin 100: 16,000,000 -> 160,000), rounded up. Rate 1 (아데나)
		# leaves every existing merchant unchanged.
		var rate: int=exchange_rate(source_currency)
		if rate>1:
			price.amount=rated_amount(int(price.amount),rate)
			price.origin=str(price.origin)+" · 원본 환율 %d로 나눔(올림, 사용자 결정 2026-11-12)" % rate
	return price

## amount / rate rounded up, at least 1.
static func rated_amount(amount: int, rate: int) -> int:
	if rate<=1:return amount
	@warning_ignore("integer_division")
	var divided: int=amount/rate
	if amount%rate!=0:divided+=1
	return maxi(1,divided)

## Original Currency.ExchangeRate (1 when the row or field is missing).
static func exchange_rate(currency_id: int) -> int:
	var row: Dictionary=preload("res://scripts/resources/current523_definition_rows.gd").row("Currency",currency_id)
	var value: Variant=row.get("ExchangeRate",1)
	return int(value) if integer(value) and int(value)>0 else 1

## The player stands in the 켄트 성 공성전 (castle_shop.gd); false without one.
func siege_running() -> bool:
	return CastleShop.siege_running(world)

## User decision 2026-11-30 (user list D): a 혈맹 상인 sells to every
## character, with or without a clan. Its rows' original clan columns
## (ClanLevelMin, LimitMinClanLevel, DaysAfterClanJoin, LimitDaysAfterClanJoin,
## LimitClanMemberRank = 혈맹 레벨·가입 일수·군주) are not read; the currency,
## the price and the item's own class / level limits stay original. The
## merchant is known by its original NPC name (기란 혈맹 상인 린, merchant 91).
## TWILIGHT 근사.
static func clan_conditions_waived(label: String) -> bool:
	return label.contains("혈맹 상인")

## True when the original merchant is linked to an NPC (EarthObjectUnit
## MerchantsID). Without the NPC definitions loaded nothing is sold.
func merchant_has_npc(merchant_id: int) -> bool:
	return not npc_definitions.loaded_sha256.is_empty() and npc_definitions.records.has(str(merchant_id))

func npc_label(merchant_id: int) -> String:
	if npc_definitions.loaded_sha256.is_empty():return ""
	return str(npc_definitions.rule_for(merchant_id).get("label",""))

## A merchant is a 잡화상인 when one of its original EarthObjects carries that
## title in DescData_Korean ("잡화상인^세린"), the same title the placed NPC
## shows ("[잡화상인] 세린"). Local rule labels ("세린 · 말하는 섬") are not read.
var _general_store_cache: Dictionary = {}
var _general_store_cache_key: String = ""
func general_store_merchant(merchant_id: int) -> bool:
	if npc_definitions.loaded_sha256.is_empty(): return false
	if _general_store_cache_key != npc_definitions.loaded_sha256:
		_general_store_cache = {}
		_general_store_cache_key = npc_definitions.loaded_sha256
	if _general_store_cache.has(merchant_id): return _general_store_cache[merchant_id]
	var general: bool = false
	for obj: Variant in npc_definitions.records.get(str(merchant_id), {}).get("object_links", []):
		if not obj is Dictionary: continue
		var object_class: Dictionary = TownNpcInputs._first("EarthObjectClass", int(obj.get("earth_object_id", -1)))
		var description: Dictionary = TownNpcInputs._first("DescData_Korean", int(object_class.get("DescID", -1))) if not object_class.is_empty() else {}
		if general_store_title(str(description.get("Description", ""))): general = true
	_general_store_cache[merchant_id] = general
	return general

static func general_store_title(full_name: String) -> bool:
	return str(TownNpcInputs.display_name(full_name).title).contains(GENERAL_STORE_TITLE)

## The item's own ItemClassLimit rows (original data): null when it has none
## (every class), else the ClassIDs of its rows not declared excluded.
func item_class_limit_ids(item_id: int) -> Variant:
	var limits: Array[Dictionary] = SkillBooks.SOURCE.related("ItemClassLimit", "ItemClassID", item_id)
	if limits.is_empty(): return null
	var ids: Array[int] = []
	for link: Dictionary in limits:
		if SkillBooks.SOURCE.declared_exclusion("ItemClassLimit", link).is_empty(): ids.append(int(link.get("ClassID", -1)))
	# Only excluded rows: no usable class restriction, so the item stays listed
	# (a wrongly hidden shelf row is worse than a listed one).
	return null if ids.is_empty() else ids

## ClassID 0 is read as every class (as patch523_craft_approx does).
static func class_limit_problem(limit_ids: Variant, class_id: int) -> String:
	if limit_ids == null: return ""
	for limit: Variant in limit_ids:
		if int(limit) == 0 or (class_id > 0 and int(limit) == class_id): return ""
	return ITEM_CLASS_MISMATCH

## Shelf/sale filter by the active character's class: skill books at the
## spell and clan merchants, and every item at a 잡화상인 (user request
## 2026-12-05 "잡화상점도 직업에서 쓸수있는아이템만 보이게해"): its books by
## their spell's learn classes, other items by their ItemClassLimit rows.
## A book at a 잡화상인 whose spell card cannot be resolved keeps only its
## ItemClassLimit reading (it is not hidden for the missing link alone).
## The skill the book `item_id` teaches, when that skill exists but is
## runtime-blocked as an own skill with no original 523 spell binding
## (skill_catalog.original_spell_bound): its blocked reason, else "".
## Contract books name their skill; native books resolve their original
## SpellClass through patch523_skill_book.
func book_own_skill_problem(item_id: int) -> String:
	var skills: Variant = world.get("original_skills")
	if skills == null or skills.get("catalog") == null: return ""
	var catalog: Object = skills.catalog
	var skill_id: String = str(SkillBooks.contract(item_id).get("skill_id", ""))
	if skill_id.is_empty():
		var native: Dictionary = _native_supply_binding(item_id, 1)
		if native.is_empty(): return ""
		var profile: Dictionary = preload("res://scripts/loot/current523_native_stack.gd").profile(native.get("record", {}))
		if profile.get("kind") != "skill_book": return ""
		var BOOK: Script = preload("res://scripts/loot/patch523_skill_book.gd")
		skill_id = str(BOOK.resolve(BOOK._adapter(catalog), profile.get("spec", {})).get("local_skill_id", ""))
	if skill_id.is_empty(): return ""
	var skill: Dictionary = catalog.record_for(skill_id)
	if skill.get("id") != skill_id or catalog.original_spell_bound(skill): return ""
	return preload("res://scripts/skills/current_official_skills.gd").blocked_reason(skill)

const FISHING = preload("res://scripts/content523/angling_removed523.gd")
## Goods not listed or sold: the item does nothing in this game (decisions
## 2026-12-24 and 2026-12-31). MerchantGoods ID → why. An item already owned
## stays, and the merchant who buys the item back (DialogActionTypeID 2) still does.
const HIDDEN_USELESS_GOODS: Dictionary = {
	51991:"마리엘라의 축복 #344221: underwater breathing, and there is no drowning rule",
	3681:NO_DROWNING, 10563:NO_DROWNING, 17094:NO_DROWNING, 45432:NO_DROWNING,
	3691:NO_CLAN_HOUSE, 10573:NO_CLAN_HOUSE, 17104:NO_CLAN_HOUSE, 45442:NO_CLAN_HOUSE,
	19292:"동물 소환 주머니 #142772: the original names no animal, odds or effect (NpcSummonSet 1972 is not in the client)",
	35832:"수호자의 성수 #223832: frees a unicorn that does not appear, with no result in the tables",
	10971:"라이트닝 블레이즈 주문서 #30551: only works inside a siege",
	18124:"전장의 신화 #133074: only works on the world siege's Land",
}
const NO_DROWNING: String = "에바의 축복 #1128: underwater breathing, and there is no drowning rule"
const NO_CLAN_HOUSE: String = "혈맹 귀환 주문서 #762: leads to a clan house, and no clan owns one"
func merchant_class_problem(sale: Dictionary, item: Dictionary) -> String:
	if sale.get("DialogActionTypeID") != 1: return ""
	if HIDDEN_USELESS_GOODS.has(int(sale.get("ID", 0))): return RETIRED_ITEMS.REASON
	var merchant_id: int = int(sale.get("MerchantsID", 0))
	if merchant_id in FISHING.MERCHANT_IDS: return RETIRED_ITEMS.REASON
	var item_id: int = int(sale.get("ItemClassID", 0))
	var book: bool = item.get("CategoryID") == SkillBooks.BOOK_CATEGORY_ID
	# Original 523 only (user rule 2026-12-08; decision 2026-12-10): a book
	# whose skill has no original spell binding is not offered at all (not
	# listed-and-refused). The shelf and quote_merchant share this rule.
	if book:
		var own: String = book_own_skill_problem(item_id)
		if not own.is_empty(): return own
	var book_merchant: bool = book and (merchant_id == SkillBooks.SKILL_MERCHANT_ID or clan_conditions_waived(str(npc_definitions.rule_for(merchant_id).get("label", ""))))
	var general: bool = general_store_merchant(merchant_id)
	if not general and not book_merchant: return ""
	var class_id: int = world.BASE508.source_class_id(str(world.job_class))
	if book_merchant: return SkillBooks.sale_class_problem(item_id, class_id)
	var limited: String = class_limit_problem(item_class_limit_ids(item_id), class_id)
	if not limited.is_empty() or not book: return limited
	var spell: String = SkillBooks.sale_class_problem(item_id, class_id)
	return "" if spell == SkillBooks.UNRESOLVED_CLASS else spell

const TIME_UNRESOLVED: String = "NPC 원본 시간 조건 해석 필요"
const BLESS_UNRESOLVED: String = "NPC 상품 축복 코드 미해석"
const ISSUABLE_BLESS_NAMES: Dictionary = {1:"Normal", 2:"Blessed", 3:"Cursed"}

## A goods row's ItemBlessCodeID is issued only when ItemBlessCode names it
## Normal, Blessed or Cursed (the three states the shared 523 supplier issues).
func bless_code_issuable(code: int) -> bool:
	if not ISSUABLE_BLESS_NAMES.has(code):return false
	var names: Variant = npc_definitions.source_semantics.get("item_bless_codes",{}) if npc_definitions != null else {}
	return not (names is Dictionary and not (names as Dictionary).is_empty()) or (names as Dictionary).get(str(code)) == ISSUABLE_BLESS_NAMES[code]

## The refusal of a time-limited goods row. MerchantGoods.LimitStartTime and
## LimitEndTime are DateTimes_Korean IDs (523: 36 sell rows, merchants 613,
## 862, 963 and 1014, every window in 2019-2020), so the original outcome
## today is no sale; the text names the original date. A row is never sold
## here, even inside its window. LimitStartHour/LimitEndHour (no 523 row uses
## them) and an ID that does not resolve keep the unresolved refusal. The
## dates are read on demand from the shared 523 definitions (no new cache).
func merchant_time_refusal(row: Dictionary, now: int = -1) -> String:
	if int(row.get("LimitStartHour",0))!=0 or int(row.get("LimitEndHour",0))!=0:return TIME_UNRESOLVED
	var start_id: int = int(row.get("LimitStartTime",0))
	var end_id: int = int(row.get("LimitEndTime",0))
	var start: Dictionary = _limit_date(start_id)
	var end: Dictionary = _limit_date(end_id)
	if (start_id!=0 and start.is_empty()) or (end_id!=0 and end.is_empty()):return TIME_UNRESOLVED
	var clock: int = _now() if now < 0 else now
	# DateTimes_Korean uses the same wall clock as _window. This only
	# selects a refusal message, never authorizes a time-limited sale.
	if calendar_offset_minutes != null:clock+=int(calendar_offset_minutes)*60
	if not end.is_empty() and clock>=_date(end):return "판매 기간이 종료된 상품입니다 (종료 %s)" % _day_text(end)
	if not start.is_empty() and clock<_date(start):return "판매 시작 전 상품입니다 (시작 %s)" % _day_text(start)
	return TIME_UNRESOLVED

func _limit_date(id: int) -> Dictionary:
	if id<=0:return {}
	var date: Dictionary = preload("res://scripts/resources/current523_definition_rows.gd").row("DateTimes_Korean",id)
	for field: String in ["Year","Month","Day","Hour","Minute"]:
		if not date.get(field) is int and not date.get(field) is float:return {}
	if int(date.Month)<1 or int(date.Month)>12 or int(date.Day)<1 or int(date.Day)>31:return {}
	return date

static func _day_text(date: Dictionary) -> String:
	return "%04d-%02d-%02d" % [int(date.Year),int(date.Month),int(date.Day)]

## One synchronous, read-only shelf build. Check the inventory and the entire
## order history once, then recheck the clock and all offer rules per row.
## Keep only display fields. Selection and both transaction quotes independently
## revalidate the current state, even if the shelf is still on screen.
func merchant_listing(ids: Array[int], preview_only: bool=false, shelf: Dictionary={}) -> Dictionary:
	var rows: Dictionary={}
	if ids.is_empty():return rows
	var state_check: Dictionary=_check_action_state(false,preview_only)
	for id: int in ids:
		var ready: Dictionary=_check_action_clock() if state_check.ok else state_check
		var quote: Dictionary=_quote_merchant_ready(id,1,preview_only,shelf.get(id,{}) if preview_only else {}) if ready.ok else ready
		rows[id]={"ok":true,"payment":quote.payment} if quote.ok else {"ok":false,"reason":str(quote.get("reason",""))}
		if quote.has("owned_count"):rows[id]["owned_count"]=quote.owned_count
		if quote.get("physical_equipment",false):rows[id]["physical_equipment"]=true
	return rows

func quote_merchant(id: int, quantity: int = 1, internal: bool = false) -> Dictionary:
	var ready: Dictionary=_ready_for_action(internal)
	return _quote_merchant_ready(id,quantity) if ready.ok else ready

## Manual general-store keypad preview. This is never used to deliver
## goods. _start and the live quote still validate every paid transaction.
var merchant_inventory_reads: int=0

func _merchant_stock(key: String) -> int:
	merchant_inventory_reads+=1
	return int(world.inventory.get(key,0))

func preview_merchant(id: int) -> Dictionary:
	var ready:=_check_action_state(false,true)
	if ready.ok:ready=_check_action_clock()
	return _quote_merchant_ready(id,1,true) if ready.ok else ready

func _quote_merchant_ready(id: int, quantity: int, preview_only: bool=false, listed: Dictionary={}) -> Dictionary:
	# Only a synchronous general-store preview can borrow the original shelf
	# rows. All payment, reservation and revalidation paths read a fresh offer.
	var offer: Dictionary=listed if preview_only and not listed.is_empty() else catalog.merchant_offer(id)
	var row: Dictionary = offer.get("goods", {})
	if RETIRED_ITEMS.item(row.get("ItemClassID")):return fail(RETIRED_ITEMS.REASON)
	var class_problem: String = merchant_class_problem(row, offer.get("item", {}))
	if not class_problem.is_empty(): return fail(class_problem)
	# Reuse just this verified quote's item and goods. Checkout still resolves a
	# fresh offer. Keep custom price owners on their own implementation.
	var price: Dictionary=_price_from_offer(id,offer) if get_script().resource_path=="res://scripts/shop/source523_shop_runtime.gd" else merchant_price(id)
	if not price.ok:return price
	var profile: Dictionary=merchant_prices.get(str(id),{})
	if quantity<1 or quantity>LIMIT:return fail("구매 수량 오류")
	for key: String in ["Enchant","ElementalEnchant"]:
		if int(row.get(key,0))!=0:return fail("NPC의 서버·카드·장비 조건 미해석")
	# User decision 2026-12-12: NPC purchases have no per-order, personal,
	# account or server quota. Preserve the source row and saved history.
	# Card ownership, skill eligibility and the remaining sale rules still apply.
	# TWILIGHT 근사: LimitBuffCardID = that card owned (card_requirement523).
	var card_rule = preload("res://scripts/cards/card_requirement523.gd")
	if int(row.get("LimitBuffCardID",0))!=0 and not card_rule.satisfied(world,int(row.LimitBuffCardID)):return fail("원본 조건: %s 카드 보유 필요" % card_rule.label(int(row.LimitBuffCardID)))
	# Clan columns read against the local clan (scripts/clan523/clan523.gd),
	# except on a 혈맹 상인's rows (user decision 2026-11-30, see below).
	if not clan_conditions_waived(npc_label(int(row.get("MerchantsID",0)))) and (int(row.get("ClanLevelMin",0))!=0 or int(row.get("LimitMinClanLevel",0))!=0 or int(row.get("DaysAfterClanJoin",0))!=0 or int(row.get("LimitDaysAfterClanJoin",0))!=0 or row.get("LimitClanMemberRank",false)):
		var clan: Variant=world.get("clan523")
		if clan==null:return fail("NPC의 혈맹 조건 미해석")
		var gate: Dictionary=clan.merchant_gate(row)
		if not gate.ok:return fail(str(gate.reason))
	var native_repeat: bool=false
	if int(row.get("LimitRepeatedBuyCardID",0))>0:
		var book: Dictionary=SkillBooks.contract(int(row.get("ItemClassID",0)))
		# A merchant-10 book whose local skill is not installed has no shop
		# book record (source523_skill_books.install skips it): it is sold as
		# the native 523 skill book with that book's own learn checks, as the
		# 기란 혈맹 상인's books already are (30 books were refused before).
		if book.is_empty() or not SkillBooks.registered(world,str(book.name),str(book.skill_id)):native_repeat=true
		else:
			var qualification: Dictionary=SkillBooks.qualification(world,row)
			if not qualification.ok:return fail(str(qualification.reason))
	# AvailableSiegeTime false = not sold while a siege runs; LimitNotInSiegeTime
	# true = sold only outside a siege: 664 such rows (e.g. 무기 방어구 상인 배틀
	# 사이드) are closed only while the player stands in the 켄트 성 공성전.
	if not row.get("AvailableSiegeTime") is bool or not row.get("LimitNotInSiegeTime") is bool:return fail("NPC 공성 시간 조건 형식 오류")
	if siege_running() and (row.AvailableSiegeTime!=true or row.LimitNotInSiegeTime==true):return fail("공성 중에는 구매할 수 없습니다")
	if int(row.get("DialogActionTypeID",0))!=1:return fail("NPC 원본 판매 동작 조건 미충족")
	# Original sale window first (MerchantGoods LimitStartTime/LimitEndTime ->
	# DateTimes_Korean), so a closed row says its own date before any local
	# offline NPC rule.
	for key: String in ["LimitStartTime","LimitEndTime","LimitStartHour","LimitEndHour"]:
		if int(row.get(key,0))!=0:return fail(merchant_time_refusal(row))
	# ItemBlessCode: only Normal/Blessed/Cursed have a meaning for a goods row;
	# 0 "Invalid" and any other code stay refused as 미해석 (no 523 sell row has one).
	if not bless_code_issuable(int(row.get("ItemBlessCodeID",0))):return fail(BLESS_UNRESOLVED)
	var local_context: Dictionary={}
	if profile.get("time_unrestricted")!=true:
		local_context=npc_definitions.context(int(row.MerchantsID),id,world)
		if not local_context.ok:return fail(str(local_context.reason))
		if int(world.level)<int(local_context.get("minimum_level",0)):return fail("NPC 원격 목록 접근은 %d레벨 이상 · %s" % [int(local_context.minimum_level),str(local_context.origin)])
		if not npc_definitions.rules.zero_hours_are_open or not npc_definitions.rules.zero_dates_are_open:return fail("NPC 0시간·0날짜 자체 동작이 비활성입니다")
		var saved_rule: String=str(state.get("npc_rule_hashes",{}).get(str(int(row.MerchantsID)),""))
		if not saved_rule.is_empty() and saved_rule!=str(local_context.rules_sha256):return fail("NPC 자체 규칙 변경 감지 · 기존 규칙으로 확인 필요")
	if int(world.level)<int(row.LimitMinLevel) or (int(row.LimitMaxLevel)>0 and int(world.level)>int(row.LimitMaxLevel)):return fail("NPC 구매 레벨 조건 미충족")
	var total: Dictionary=Catalog._checked_product([price.amount,quantity])
	var count: Dictionary=Catalog._checked_product([row.Amount,quantity])
	if not total.ok or not count.ok or int(total.value)<1 or int(count.value)<1:return fail("NPC 금액·상품 수량 범위 오류")
	var payment: Dictionary=_token(int(price.unit_id),int(price.class_id),int(total.value))
	var debit: Dictionary=_resolve(payment,false,world.inventory,int(world.gold),preview_only)
	if not debit.ok:return debit
	var binding: Dictionary=debit.binding
	var balance: int=int(world.gold) if binding.get("gold",false) else int(world.inventory.get(str(binding.name),0))
	if balance<int(payment.amount):return fail("NPC 구매 재화 부족")
	if not binding.get("gold",false) and (world._item_locked(str(binding.name),"") or not world._enhancement_kind_for_record(binding.get("record",{})).is_empty()):return fail("잠긴 재료·장비를 결제에 사용할 수 없습니다")
	var token: Dictionary=_token(4,int(row.ItemClassID),int(count.value))
	var old_restoration_name: String = str(legacy_restoration_keys.get(int(row.ItemClassID),""))
	if not old_restoration_name.is_empty() and (row.get("ItemBlessCodeID") != 1 or row.get("Enchant") != 0):
		return fail("NPC 회복제의 축복·강화 상태 확인 필요")
	var target: Dictionary=_resolve(token,true,world.inventory,int(world.gold),preview_only)
	# A goods row with no bound name record resolves to the shared 523 supplier
	# (_resolve -> _native_supply_binding, native_supply): it is issued by that
	# supplier with the row's own ItemBlessCodeID and a receipt, never as a
	# bare name balance (#1513 deleted the Inven name rows that used to bind
	# these goods, e.g. 장검 (각인) #929).
	# A blessed/cursed goods row (MerchantGoods.ItemBlessCodeID 2/3: 41 sell
	# rows) is always issued by the shared 523 supplier with that row's own
	# bless code, never as a bound plain name (which would issue it normal).
	var row_bless: int=int(row.get("ItemBlessCodeID",1))
	if not target.ok or target.binding.get("native_supply",false) or target.binding.get("exact_native",false) or row_bless!=1:
		# An original 523 item the game owns as a physical stack (e.g. the
		# native skill books of 기란 혈맹 상인 and of the skill-book merchant)
		# is issued by the shared 523 supplier at claim time, with its receipt.
		# _resolve already obtained the normal supplier binding for this item.
		# Reuse it only inside this quote. A different bless needs its own key.
		var resolved_normal: bool=row_bless==1 and target.ok and target.binding.get("native_supply",false)
		var native: Dictionary=target.binding if resolved_normal else _native_supply_binding(int(row.ItemClassID),row_bless)
		if native.is_empty():return target if not target.ok and row_bless==1 else fail("원본 상품 축복 상태 확인 필요")
		token["native_supply"]=true;token["bless_raw"]=row_bless
		target={"ok":true,"binding":native}
	if native_repeat:
		var repeat: Dictionary=SkillBooks.native_repeat_qualification(world,row,target.binding.get("record",{}))
		if not repeat.ok:return fail(str(repeat.reason))
	var stack_limit: int=int(target.binding.get("stack_limit",target.binding.get("record",{}).get("source_max_stack",0)))
	var stocked: int = 0 if preview_only else _merchant_stock(str(target.binding.get("name","")))
	if not old_restoration_name.is_empty():
		stack_limit = int(Restoration.SOURCE.row("ItemClass",int(row.ItemClassID)).get("MaxStackAmount",0))
		if not preview_only:
			merchant_inventory_reads+=1
			stocked=restoration_stock_count(int(row.ItemClassID),world.inventory)
	# The keypad counts whole bundles. The supplier checks item units.
	@warning_ignore("integer_division")
	var max_quantity: int=LIMIT/int(row.Amount)
	if stack_limit>0:
		if stocked>stack_limit-int(count.value):
			var full: Dictionary=fail("원본 단일 스택 수량 한도 초과")
			full["owned_count"]=stocked
			return full
		@warning_ignore("integer_division")
		max_quantity=mini(max_quantity,(stack_limit-stocked)/int(row.Amount))
	var equipment: bool=not world._enhancement_kind_for_record(target.binding.get("record",{})).is_empty()
	if equipment:
		# Do not charge for a box that _grant could never unpack.
		if not token.get("native_supply",false):
			if int(count.value)>BOUND_EQUIPMENT_GRANT_LIMIT:return fail("한 번에 수령할 장비가 너무 많습니다")
			@warning_ignore("integer_division")
			max_quantity=mini(max_quantity,BOUND_EQUIPMENT_GRANT_LIMIT/int(row.Amount))
		var record: Dictionary=target.binding.get("record",{})
		if local_context.is_empty() or not npc_definitions.supports_normal_equipment(int(row.MerchantsID),int(row.get("ItemBlessCodeID",0))) or record.get("blessed",false) or str(record.get("bless_state","")).to_lower() in ["blessed","cursed","축복","저주"] or str(record.get("name","")).begins_with("축복받은 "):return fail("NPC 장비 축복·강화 지급 조건 미확정")
	# Period/deleted goods are read from original data only, never from the
	# item name (audit #1539; user decision 2026-12-08): ItemClass.TestItem
	# below, the removed/retired lists (RETIRED_ITEMS, checked at the top:
	# removed_items523 holds the deleted event items) and, for a native 523
	# item, the 523 supplier's resolved lifetime
	# (current523_native_stack.supply_profile). ItemClass has no period or
	# delete column of its own. The old "기간/삭제/이벤트" name match is gone.
	# A 혈맹 상인 box is a TestItem row only that shop sells (_clan_merchant_goods).
	var clan_box: bool=int(target.binding.get(CLAN_GOODS_BOX,0))==int(row.ItemClassID)
	if offer.item.get("TestItem",false) and not clan_box:return fail("NPC 기간제·테스트 상품 조건 미확정")
	# A general-store shelf discards source_reference immediately. Only
	# project the exclusion flag here. Individual previews, different
	# catalog adapters, reservations and purchases keep the full graph.
	var shelf_only: bool=preview_only and not listed.is_empty() and catalog.get_script()==Catalog
	var identity: Dictionary=catalog.shelf_identity(int(row.ItemClassID)) if shelf_only else _source_item_identity(int(row.ItemClassID))
	if identity.get("excluded")==true and not clan_box:return fail("원본 아이템 선언으로 제외된 NPC 상품입니다")
	var quoted: Dictionary={"ok":true,"can_purchase":true,"offer_id":id,"quantity":quantity,"name":str(target.binding.name),"payment":payment,"payment_binding":binding,"goods":[token],"price_origin":str(price.origin)}
	# Display only. Neither value is saved with the order or trusted at checkout.
	quoted["max_quantity"]=max_quantity
	if preview_only:quoted["manual_preview"]=true
	else:quoted["owned_count"]=stocked
	if target.binding.get("native_equipment",false) or equipment:quoted["physical_equipment"]=true
	quoted["source_reference"]={"item":identity,"goods":row,"reference_only":true,"can_purchase":false}
	if target.binding.get("record",{}).has("source523_shop_use_origin") and npc_definitions.source_semantics.get("item_bless_codes",{}).get(str(int(row.get("ItemBlessCodeID",0))))!="Normal":return fail("NPC 소모품 축복·저주 스택은 별도 연결 필요")
	if target.binding.get("record",{}).has("source523_shop_use_origin"):quoted["use_origin"]=str(target.binding.record.source523_shop_use_origin)
	if not local_context.is_empty():quoted.merge({"npc_label":local_context.label,"rule_origin":local_context.origin,"npc_merchant_id":int(row.MerchantsID),"npc_rules_sha256":local_context.rules_sha256,"npc_pack_sha256":local_context.npc_pack_sha256})
	if not local_context.is_empty() and not npc_definitions.input_identity.is_empty():
		var npc_input_error: String=npc_input_identity_problem(npc_definitions.input_identity,str(local_context.npc_pack_sha256),str(catalog.loaded_sha256))
		if not npc_input_error.is_empty():return fail(npc_input_error)
		quoted["source_npc_input_identity"]=npc_definitions.input_identity.duplicate(true)
	return quoted

const Carry=preload("res://scripts/loot/carried_weight523.gd")

func _carry():
	var policy: Variant=world.get("carried_weight")
	return policy if policy!=null else Carry.new()

const PENDING_SLOTS=-2

## Only at keypad open and checkout. Listing every offer must never weigh the
## bag once per row. Quantities in a quote/order are whole MerchantGoods lots.
func bag_limits(quote: Dictionary, cart: Variant=null) -> Dictionary:
	var policy = _carry()
	var lots: int=int(quote.quantity)
	var pay: Dictionary=quote.payment_binding
	var currency: String=str(pay.get("name",""))
	var cash: bool=pay.get("gold",false)
	var balance: int=int(world.gold) if cash else int(world.inventory.get(currency,0))
	@warning_ignore("integer_division")
	var cost: int=int(quote.payment.amount)/lots
	@warning_ignore("integer_division")
	var bundle: int=int(quote.goods[0].amount)/lots
	@warning_ignore("integer_division")
	var limit: int=mini(int(quote.max_quantity),balance/cost)
	var units: int=policy.unit(str(quote.name),world.item_weight_index)
	var credit: int=0 if cash else policy.unit(currency,world.item_weight_index)
	@warning_ignore("integer_division")
	if (units>0 and bundle>Carry.MAX_UNITS/units) or (credit>0 and cost>Carry.MAX_UNITS/credit):return fail("무게 범위 초과")
	var gross: int=units*bundle
	var net: int=gross-credit*cost
	# Reuse the same bag snapshot only within a single synchronous checkout.
	var preview: bool=quote.get("manual_preview",false)
	var snapshot: Dictionary=cart if cart is Dictionary else {}
	if snapshot.is_empty():
		snapshot.capacity=int(world._carrying_capacity())*int(policy.scale)
		if preview:
			# Weight is already published in exact point fractions by Main.
			# No sale grid, product counts, bag slots or inventory walk here.
			var state_view: Dictionary=world.hud.character_state
			if not state_view.has("carried_points"):return fail("가방 무게를 확인한 후 다시 선택하세요")
			snapshot.current=roundi(float(state_view.carried_points)*policy.scale)
			snapshot.slots=PENDING_SLOTS
		else:
			snapshot.current=policy.total(world.inventory,world.item_weight_index)
			snapshot.slots=world._merchant_free_slots() if world.has_method("_merchant_free_slots") else -1
	var capacity: int=snapshot.capacity
	var current: int=snapshot.current
	var free: int=capacity-current
	if net>0:
		@warning_ignore("integer_division")
		limit=mini(limit,maxi(0,free)/net)
	if limit<1 or (net<=0 and free<net):return fail("무게 한도 초과 · 구매하지 않았습니다")
	var slots: int=snapshot.slots
	var physical: bool=quote.get("physical_equipment",false)
	var new_stack: bool=not preview and not physical and _merchant_stock(str(quote.name))<=0
	if slots>=0:
		if physical:
			@warning_ignore("integer_division")
			limit=mini(limit,slots/bundle)
		elif slots==0 and new_stack:limit=0
		if limit<1:return fail("가방 공간 부족")
	var result: Dictionary={"ok":true,"maximum":limit,"bundle":bundle,"gross":gross,"scale":policy.scale,
		"current":current,"capacity":capacity,"net":net,"cost":cost,"balance":balance,
		"currency":"아데나" if cash else currency,"currency_id":quote.payment.class_id,
		"name":quote.name,"class_id":quote.goods[0].class_id,"bless":quote.goods[0].get("bless_raw",0),
		"owned":quote.get("owned_count",0)}
	if preview:
		result.erase("owned")
		result.manual_preview=true

	if cart is Dictionary:
		result.bless=int(quote.source_reference.goods.get("ItemBlessCodeID",1))
		result.merge({"slots":slots,"physical":physical,"new_stack":new_stack,"cash":cash,
			"merchant":int(quote.source_reference.goods.MerchantsID),"rules":quote.get("npc_rules_sha256","")})
	return result

# ConstantData 53094, ShopCartMaxSlotCount. This limits distinct rows,
# never the number of lots of a product.
const CART_SLOTS=20

## Reserve the OTHER rows at their displayed counts. The active MAX row
## alone changes quantity. All arithmetic uses whole lots and carried units.
@warning_ignore("integer_division")
static func cart_limits(raw: Dictionary, lines: Dictionary, id: int) -> Dictionary:
	if not raw.ok:return raw
	if lines.size()>=CART_SLOTS and not lines.has(id):return fail("장바구니가 가득 찼습니다")
	var result: Dictionary=raw.duplicate()
	var money: int=raw.balance
	var slots: int=raw.slots
	for other: int in lines:
		if other==id:continue
		var row: Dictionary=lines[other]
		var item: Dictionary=row.raw
		if slots==-1 or not raw.cash or not item.cash or raw.merchant!=item.merchant or raw.name==item.name:
			return fail("이 상품은 별도로 구매해 주세요")
		var count: int=row.count
		if count<1 or count>int(item.maximum) or count>money/int(item.cost):return fail("아데나 부족")
		money-=count*int(item.cost)
		if int(item.net)>0 and count>(int(raw.capacity)-int(result.current))/int(item.net):return fail("무게 한도 초과")
		result.current+=count*int(item.net)
		if slots>=0:
			slots-=count*int(item.bundle) if item.physical else int(item.new_stack)
			if slots<0:return fail("가방 공간 부족")
	result.maximum_money=money
	result.maximum=mini(int(raw.maximum),money/int(raw.cost))
	if slots>=0:
		if raw.physical:result.maximum=mini(result.maximum,slots/int(raw.bundle))
		elif slots==0 and raw.new_stack:return fail("가방 공간 부족")
	if int(raw.net)>0:result.maximum=mini(result.maximum,(int(raw.capacity)-int(result.current))/int(raw.net))
	if result.maximum<1:return fail("잔액 또는 무게 한도 초과")
	result.raw=raw
	return result

## What the buyer agreed to: the product, its bundle, its price and its
## currency. Weight, wallet and bag slots move by themselves while hunting
## (AUTO potions, picked up adena, a buff that ends), so they are never
## compared: checkout asks the live bag for them.
const TERMS: Array[String]=["name","class_id","bless","bundle","cost","currency","currency_id"]
static func matches_preview(live: Dictionary, shown: Dictionary) -> bool:
	return TERMS.all(func(key: String) -> bool:return live.get(key)==shown.get(key)) and live.get("rules","")==shown.get("rules",live.get("rules",""))

## The lots of a count chosen as MAX or as a weight share that the bag takes
## now, never more than the count shown.
static func settled_lots(limits: Dictionary, count: int, target: int) -> int:
	return mini(count,weight_lots(limits,target) if target!=0 else int(limits.maximum))

## Why `count` lots no longer fit into `limits`.
@warning_ignore("integer_division")
static func _short_reason(limits: Dictionary, count: int) -> String:
	if count>int(limits.balance)/int(limits.cost):return "아데나 부족" if limits.get("cash",true) else "NPC 구매 재화 부족"
	if int(limits.net)>0 and count>maxi(0,int(limits.capacity)-int(limits.current))/int(limits.net):return "무게 한도 초과"
	return "가방 공간 부족"

static func _bought_less(names: PackedStringArray) -> Dictionary:
	return {"bought_less":true,"reason":"구매 완료 · 지금 살 수 있는 만큼만 샀습니다 · "+", ".join(names)}

static func _less_text(limits: Dictionary, count: int, shown: int) -> String:
	return "%s %d개 (고른 수량 %d개)" % [str(limits.name).get_slice(" · 원본#",0),count*int(limits.bundle),shown*int(limits.bundle)]

func buy_merchant_cart(lines: Dictionary) -> Dictionary:
	if lines.is_empty() or lines.size()>CART_SLOTS:return fail("장바구니를 다시 확인하세요")
	if lines.size()==1:
		var line: Dictionary=lines.values()[0]
		return buy_cart_order(line.id,line.count,line.target,line.raw,line.get("most",false))
	var started: Dictionary=_start()
	if not started.ok:return started
	var result: Dictionary=_settle_cart(lines)
	_busy=false
	return result

const CHANGED="구매 조건이 바뀌었습니다. 다시 확인하세요"

## A row whose count was MAX or a weight share, not a typed number.
static func _flexible(line: Dictionary) -> bool:
	return int(line.get("target",0))!=0 or line.get("most",false)==true

func _settle_cart(lines: Dictionary) -> Dictionary:
	var snapshot: Dictionary={}
	var raws: Dictionary={}
	var quotes: Dictionary={}
	var settled: Dictionary={}
	var less: PackedStringArray=[]
	var gold: int=world.gold
	for id: int in lines:
		var line: Dictionary=lines[id]
		# _start already checked the clock, save and full bag once.
		var quote: Dictionary=_quote_merchant_ready(id,1 if _flexible(line) else int(line.count))
		if not quote.ok:return quote
		var raw: Dictionary=bag_limits(quote,snapshot)
		if not raw.ok:return raw
		if not raw.cash or not matches_preview(raw,line.raw):return fail(CHANGED)
		quotes[id]=quote
		raws[id]=raw
	# Counts the buyer typed first; a MAX or weight share row takes what is left.
	for flexible: bool in [false,true]:
		for id: int in lines:
			var line: Dictionary=lines[id]
			if _flexible(line)!=flexible:continue
			var limits: Dictionary=cart_limits(raws[id],settled,id)
			if not limits.ok:return limits
			var count: int=settled_lots(limits,line.count,line.target) if flexible else int(line.count)
			if count<1 or count>int(limits.maximum):return fail(_short_reason(limits.merged({"balance":limits.maximum_money},true),maxi(1,count)))
			if flexible:
				quotes[id]=_quote_merchant_ready(id,count)
				if not quotes[id].ok:return quotes[id]
			if count<int(line.count):less.append(_less_text(raws[id],count,line.count))
			settled[id]={"raw":raws[id],"count":count}
			gold-=int(quotes[id].payment.amount)
	var next: Dictionary=export_state()
	var ids: Array[String]=[]
	var goods: Array=[]
	for quote: Dictionary in quotes.values():
		var key: String="merchant:"+str(quote.source_reference.goods.get("MerchantGoodGUID",quote.offer_id))
		var added: Dictionary=_append_order(next,quote,"merchant",key)
		if not added.ok:return added
		ids.append(added.order_id)
		next.orders[added.order_id].status="claimed"
		next.orders[added.order_id].claimed_at=_now()
		goods.append_array(quote.goods)
	var granted: Dictionary=_grant(goods,world.inventory.duplicate(true),gold,_staged_table(),world.next_item_instance_id)
	if not granted.ok:return granted
	var result: Dictionary=_commit(next,granted.inventory,granted.gold,granted.instances,granted.next_id,{},true)
	if result.ok:
		_publish_granted_weight(granted.weight_units)
		result.merge({"order_ids":ids,"delivered":true,"reason":"구매 완료 · 가방에 넣었습니다"})
		result["counts"]=settled.keys().reduce(func(counts: Dictionary, id: int) -> Dictionary:
			counts[id]=settled[id].count
			return counts,{})
		if not less.is_empty():result.merge(_bought_less(less),true)
	return result

## MAX targets the final carried weight. Use fixed point throughout and
## include the weight released when paying with an inventory currency.
static func weight_lots(limits: Dictionary, target: int) -> int:
	if target not in [499,829] or int(limits.get("net",0))<=0:return 0
	var capacity: int=int(limits.capacity)
	@warning_ignore("integer_division")
	var budget: int=(capacity/1000)*target+(capacity%1000)*target/1000
	@warning_ignore("integer_division")
	return mini(int(limits.maximum),maxi(0,budget-int(limits.current))/int(limits.net))

func buy_merchant_at_weight(id: int, quantity: int, target: int, preview: Dictionary) -> Dictionary:
	if target not in [499,829]:return fail("무게 비율을 다시 선택하세요")
	return _checkout_merchant(id,quantity,Delivery.BAG,target,preview,false)

func buy_cart_order(id: int, quantity: int, target: int, preview: Dictionary, most: bool=false) -> Dictionary:
	if preview.is_empty() or target not in [0,499,829]:return fail("구매 조건을 다시 확인하세요")
	return _checkout_merchant(id,quantity,Delivery.BAG,target,preview,most)

## `most`: the count was the keypad's MAX, so a bag that takes a little less
## by now buys what still fits.
func buy_merchant(id: int, quantity: int = 1, delivery: int = Delivery.BOX, most: bool = false) -> Dictionary:
	return _checkout_merchant(id,quantity,delivery,0,{},most)

func _checkout_merchant(id: int, quantity: int, delivery: int, target: int, preview: Dictionary, most: bool) -> Dictionary:
	var started: Dictionary=_start()
	if not started.ok:return started
	var shown: int=quantity
	var limits: Dictionary={}
	if delivery==Delivery.BAG and quantity>0 and (most or target!=0):
		var single: Dictionary=_quote_merchant_ready(id,1)
		if single.ok:limits=bag_limits(single,{} if preview.has("slots") else null)
		if not single.ok or not limits.ok:
			_busy=false
			return limits if single.ok else single
		quantity=settled_lots(limits,quantity,target)
		if quantity<1:
			_busy=false
			return fail("무게 한도 초과 · 구매하지 않았습니다")
	var prepared: Dictionary=_quote_merchant_ready(id,quantity)
	if not prepared.ok:_busy=false;return prepared
	if delivery==Delivery.BAG:
		limits=bag_limits(prepared,{} if preview.has("slots") else null)
		if not limits.ok or quantity>int(limits.maximum):
			_busy=false
			return fail(str(limits.get("reason","")) if not limits.ok else _short_reason(limits,quantity)+" · 구매하지 않았습니다")
		if not preview.is_empty() and not matches_preview(limits,preview):
			_busy=false
			return fail(CHANGED)
	var grant: Dictionary=prepared.goods[0]
	if grant.get("native_supply",false) and int(grant.amount)>BOUND_EQUIPMENT_GRANT_LIMIT:
		if delivery!=Delivery.BAG:
			# Deferred delivery must pass the same supplier's quantity checks.
			var check: Dictionary=preload("res://scripts/loot/patch523_item_inventory.gd").quote_grant(world,{"item_class_id":grant.class_id,"amount":grant.amount,"bless_raw":grant.bless_raw,"enchant":0})
			if not check.ok:
				_busy=false
				return fail(str(check.get("error","원본 지급 실패"))+" · 구매하지 않았습니다")
	var result: Dictionary=_purchase(prepared,"merchant","merchant:"+str(catalog.merchant_offer(id).goods.get("MerchantGoodGUID",id)),delivery)
	if result.get("ok",false) and delivery==Delivery.BAG:
		result["counts"]={id:quantity}
		if quantity<shown:result.merge(_bought_less([_less_text(limits,quantity,shown)]),true)
	return result

## --- Selling to a merchant (original BuyList) -------------------------------
## The client's 아이템 매입 상인 rows: MerchantGoods with DialogActionTypeID 2
## (BuyList), one per ItemClassID (normal bless, +0), price = ItemClass.Cost ×
## Percentage / 100 × Amount adena (user list 2026-11-21 #16: the 잡화상인
## buys with these rows, TWILIGHT 근사 for the seller NPC).
const BUY_LIST_ACTION: int = 2
## ItemClassID -> the MerchantGoods ID of its BuyList row (ints only; the row
## is read on demand: every sale, automatic selling included, now asks it, and
## keeping 1,293 whole row dictionaries cost about 3.5 MB).
var _buy_rows: Dictionary = {}

func buy_row(item_class_id: int) -> Dictionary:
	if RETIRED_ITEMS.item(item_class_id):return {}
	if _buy_rows.is_empty() and catalog != null and catalog.available():
		var rows: Array = catalog.buy_list_rows() if catalog.get_script() == Catalog else catalog.rows("MerchantGoods")
		for row: Dictionary in rows:
			if int(row.get("DialogActionTypeID", 0)) != BUY_LIST_ACTION or int(row.get("ItemBlessCodeID", 0)) != 1 or int(row.get("Enchant", 0)) != 0: continue
			var id: int = int(row.get("ItemClassID", 0))
			if RETIRED_ITEMS.item(id):continue
			if not _buy_rows.has(id) or int(row.ID) < int(_buy_rows[id]): _buy_rows[id] = int(row.ID)
	if not _buy_rows.has(item_class_id):return {}
	var found: Dictionary = catalog.record("MerchantGoods", int(_buy_rows[item_class_id]))
	return found if int(found.get("ItemClassID", -1)) == item_class_id and int(found.get("DialogActionTypeID", 0)) == BUY_LIST_ACTION else {}

## The original ItemClass of an owned item (a physical `id`, else the stack).
func _owned_class(name: String, id: String) -> Dictionary:
	var record: Dictionary
	if not id.is_empty():
		var entry: Variant = world.item_instances.get(id, {})
		if not entry is Dictionary or entry.get("name") != name: return {}
		if entry.has("record") and not entry.record is Dictionary: return {}
		record = entry.record if entry.has("record") else world._find_catalog_item_record(name)
	else: record = world._find_catalog_item_record(name)
	var class_id: int = int(record.get("source_item_class_id", 0))
	if class_id <= 0 and str(record.get("sourceId", "")).is_valid_int(): class_id = int(str(record.sourceId))
	return {"record": record, "class_id": class_id, "bless": owned_bless(record, world.item_instances.get(id, {}) if not id.is_empty() else {})}

## The blessing a buyer sees: 축복 부여 marks the owned piece (bless_state) while
## its record keeps the class's normal bless; the original buys normal bless only.
static func owned_bless(record: Dictionary, physical: Dictionary) -> int:
	var raw: int = int(record.get("source_bless_raw", 1))
	return 2 if raw == 1 and preload("res://scripts/equipment_blessing.gd").is_blessed(physical, record) else raw

## Sale of `quantity` of `name` (equipment: its physical `id`) at the original
## buy row: {ok, payment, unit, row, ...} or the refusal.
func sale_quote(name: String, quantity: int, id: String = "") -> Dictionary:
	var ready: Dictionary = _ready_for_action()
	if not ready.ok: return ready
	var rule: Dictionary = sale_rule(name, quantity, id)
	if not rule.ok: return rule
	var total: Dictionary = Catalog._checked_product([rule.unit, quantity])
	if not total.ok or int(world.gold) > LIMIT - int(total.value): return fail("판매 금액 범위 초과")
	rule["payment"] = int(total.value)
	return rule

## Whether this item sells at the original buy row, whatever the wallet or a
## running transaction: sale_quote and the sale list (sellable523.gd) share it.
func sale_rule(name: String, quantity: int, id: String = "") -> Dictionary:
	if quantity < 1: return fail("판매 수량 오류")
	var held: Dictionary = {}
	if name.begins_with(HELD_TRADE.PREFIX):
		held = HELD_TRADE.quote(world, name, id, quantity, false)
		if not held.ok: return fail(held.reason)
	var owned: Dictionary = _owned_class(name, id) if held.is_empty() else {
		"record": held.record, "class_id": int(held.record.source_item_class_id),
		"bless": int(held.record.source_bless_raw),
	}
	if owned.is_empty() or int(owned.class_id) <= 0: return fail(NOT_ON_BUY_LIST)
	var priced: Dictionary = buy_list_price(int(owned.class_id), int(owned.bless))
	if not priced.ok:
		priced["item_class_id"] = int(owned.class_id)
		return priced
	var row: Dictionary = priced.row
	var each: int = int(priced.unit)
	if int(world.inventory.get(name, 0)) < quantity: return fail("판매할 수량이 부족합니다")
	if world._item_locked(name, id): return fail("잠긴 아이템은 판매할 수 없습니다")
	var STACK: Script = preload("res://scripts/loot/current523_native_stack.gd")
	var equipment: bool = not world._enhancement_kind_for_record(owned.record).is_empty()
	if equipment:
		if id.is_empty() or quantity != 1: return fail("장비는 한 개씩 판매합니다")
		if int(world.item_instances[id].get("level", 0)) != 0: return fail("원본 매입은 +0 장비만 받습니다")
		for slot: Variant in world.equipped_items.values():
			if slot is Dictionary and str(slot.get("instance_id", "")) == id: return fail("장착 중인 장비는 판매할 수 없습니다")
	elif held.is_empty() and not id.is_empty():
		# A receipted original stack (드랍·상점·상자 묶음) is sold from its own
		# receipt, up to that receipt's remaining count.
		var entry: Variant = world.item_instances.get(id, {})
		if not entry is Dictionary or not entry.has(STACK.RECEIPT): return fail("소모품에 장비 ID를 사용할 수 없습니다")
		if int(STACK.proof(world, id).get("remaining", 0)) < quantity: return fail("판매할 수량이 부족합니다")
		# The receipt owner refuses these two when the sale debits them.
		if entry.has(STACK.TOKEN_RANK): return fail("강화된 비착용 토큰은 매입 미연결 · 보유 보존")
		var expired: String = preload("res://scripts/loot/patch523_monster_drops.gd").deadline_problem(owned.record, int(world.ui_preferences.get("patch523_source_clock_offset_minutes", 540)))
		if not expired.is_empty(): return fail(expired)
	elif held.is_empty():
		var ids: Array[String] = []
		for uid: String in world.item_instances:
			var entry: Variant = world.item_instances[uid]
			if entry is Dictionary and entry.get("name") == name: ids.append(uid)
		# A name row may sell only the older stock above all exact claims.
		if not ids.is_empty() and quantity > STACK.warehouse_legacy_quantity(world, name, world.inventory[name], world.item_instances, ids, false):
			return fail("선택한 수량이 이전 저장 보유량을 초과합니다")
	return {"ok": true, "name": name, "id": id, "quantity": quantity, "unit": each, "equipment": equipment, "held": held, "item_class_id": int(owned.class_id), "buy_row": int(row.ID), "price_basis": str(priced.price_basis)}

## The original sale price of one ItemClass: its BuyList row (MerchantGoods
## DialogActionTypeID 2, normal bless, +0) at ItemClass.Cost × Percentage / 100
## × Amount adena, or the refusal. The one price every NPC sale uses (store
## window, the TWILIGHT sale screen and automatic selling): an item the
## original BuyList does not list is not bought (audit #1539).
const NOT_ON_BUY_LIST: String = "원본 매입 대상이 아닙니다 · 원본 매입 목록(BuyList)에 없는 아이템은 판매할 수 없습니다"
var _buy_prices: Dictionary = {} # Vector2i(ItemClass, bless) -> answer; the catalog is fixed.
func buy_list_price(item_class_id: int, bless: int = 1) -> Dictionary:
	var key := Vector2i(item_class_id, bless)
	if _buy_prices.has(key): return _buy_prices[key].duplicate()
	var answer: Dictionary = _buy_list_price(item_class_id, bless)
	if catalog != null and catalog.available(): _buy_prices[key] = answer
	return answer.duplicate()

func _buy_list_price(item_class_id: int, bless: int) -> Dictionary:
	if catalog == null or not catalog.available(): return fail("원본 매입 목록을 읽을 수 없어 판매하지 않습니다")
	var row: Dictionary = buy_row(item_class_id) if item_class_id > 0 else {}
	if row.is_empty(): return fail(NOT_ON_BUY_LIST)
	if bless != 1: return fail("원본 매입은 일반 아이템만 받습니다")
	var item: Dictionary = catalog.record("ItemClass", item_class_id)
	var unit: Dictionary = Catalog._checked_product([item.get("Cost", 0), row.get("Percentage", 0), row.get("Amount", 1)])
	if not unit.ok: return fail("매입가 계산 범위 오류")
	@warning_ignore("integer_division")
	var each: int = int(unit.value) / 100
	if each < 1: return fail("원본 매입가 0")
	return {"ok": true, "unit": each, "row": row, "price_basis": "원본 매입행 #%d · Cost %d × %d%%" % [int(row.ID), int(item.get("Cost", 0)), int(row.get("Percentage", 0))]}

## Sells at the original buy row: the item leaves (a receipted original stack
## through its receipts, an equipment instance whole) and the adena arrives in
## one save.
func sell_to_merchant(name: String, quantity: int, id: String = "") -> Dictionary:
	var quote: Dictionary = sale_quote(name, quantity, id)
	if not quote.ok: return quote
	var started: Dictionary = _start()
	if not started.ok: return started
	quote = sale_quote_internal(name, quantity, id)
	if not quote.ok: _busy = false; return quote
	var inventory: Dictionary
	var instances: Dictionary
	var extra: Dictionary = {}
	if quote.equipment and quote.held.is_empty():
		inventory = world.inventory.duplicate(true)
		instances = _staged_table()
		instances.erase(id)
		inventory[name] = int(inventory.get(name, 0)) - 1
	elif not quote.held.is_empty():
		var consumed: Dictionary = HELD_TRADE.stage(world, quote.held, quantity)
		if not consumed.get("ok", false): _busy = false; return fail(str(consumed.get("reason", HELD_TRADE.NO_TRADE)))
		inventory = consumed.overrides.inventory
		instances = consumed.overrides.item_instances
		extra["quest_state"] = consumed.overrides.quest_state
	elif not id.is_empty():
		var debit: Dictionary = native_debit(name, quantity, id)
		if not debit.get("ok", false): _busy = false; return fail(str(debit.get("reason", "원본 물리 차감 실패")) + " · 판매하지 않았습니다")
		inventory = debit.overrides.inventory
		instances = debit.overrides.item_instances
		extra["consumable_state"] = debit.overrides.consumable_state
	else:
		inventory = world.inventory.duplicate(true)
		instances = world.item_instances
		inventory[name] = int(inventory.get(name, 0)) - quantity
	if int(inventory.get(name, 0)) <= 0: inventory.erase(name)
	var result: Dictionary = _commit(export_state(), inventory, int(world.gold) + int(quote.payment), instances, int(world.next_item_instance_id), extra)
	if result.ok: result.merge({"name": name, "quantity": quantity, "payment": int(quote.payment), "reason": "판매 완료 · %s 아데나" % str(int(quote.payment))})
	return result

func sale_quote_internal(name: String, quantity: int, id: String) -> Dictionary:
	_busy = false
	var quote: Dictionary = sale_quote(name, quantity, id)
	_busy = true
	return quote

func orders() -> Array:
	var result: Array = []
	for id: String in state.orders:
		if state.orders[id].status != "pending": continue
		var row: Dictionary = state.orders[id].duplicate(true)
		row["id"] = id
		result.append(row)
	return result

func _native_supply_binding(item_class_id: int, bless: int) -> Dictionary:
	if RETIRED_ITEMS.item(item_class_id):return {}
	if PERIOD.TARGETS.has(PERIOD.canonical(item_class_id)):
		var consolidated: Dictionary = preload("res://scripts/loot/patch523_item_inventory.gd").period_record(world,item_class_id,bless)
		return {"name":str(consolidated.name),"record":consolidated,"native_supply":true} if not consolidated.is_empty() else {}
	var D: Script=preload("res://scripts/loot/patch523_monster_drops.gd")
	var summary: Dictionary=D.definition_id(str(item_class_id))
	if summary.is_empty() or summary.get("original_item",{}).get("TestItem",true):return {}
	var base: Dictionary=summary.get("native_record",{})
	var record: Dictionary=D.variant_item(base,bless)
	var catalog_row: Dictionary=world._catalog_item_from_source_id(str(record.get("sourceId","")))
	# The shared 523 supplier's own rule (patch523_item_inventory._prepare): a
	# blessed/cursed non-equipment stack (" · 축복"/" · 저주") is no catalog row
	# of its own but the variant of its registered base row (bless_stack_record).
	if catalog_row.is_empty() and bless in [2,3] and not record.is_empty() and not D.equipment(record):
		var base_row: Dictionary=world._catalog_item_from_source_id(str(base.get("sourceId","")))
		if D.matches(base_row,base):catalog_row=D.variant_item(base_row,bless)
	# The symbol owner's material (축복의 성수) is registered under its own row:
	# the 523 supplier gives it as that owner keeps it (counted_waters523.gd). A
	# dated or event water is refused by the owner, as every other grant is.
	if catalog_row.get("type")=="문양 재료" and world.has_method("source_symbol_reward_record"):
		var unit: Dictionary=world.source_symbol_reward_record(item_class_id,catalog_row,summary.original_item) if bless==1 else {}
		return {"name":str(unit.name),"record":unit,"native_supply":true,"symbol_material":true,"stack_limit":mini(10000,int(summary.original_item.get("MaxStackAmount",0)))} if not unit.is_empty() else {}
	if record.is_empty() or not D.matches(catalog_row,record):return {}
	# Original equipment (e.g. 무관의 장검, 몽둥이) is issued as +0 physical
	# instances by the same 523 supplier; other items need a stack owner.
	if D.equipment(record):return {"name":str(record.name),"record":record,"native_supply":true,"native_equipment":true}
	if preload("res://scripts/loot/current523_native_stack.gd").supply_profile(record).is_empty():return {}
	return {"name":str(record.name),"record":record,"native_supply":true,"stack_limit":int(summary.original_item.get("MaxStackAmount",record.get("source_max_stack",0)))}

## The 523 supplier binding of a bound bare-name record that is exactly the
## ItemClass `item_class_id` (exact523_grant_key), or {}. A skill-book
## merchant book must be the native skill book of the same BuffCard, so
## reading it learns the same skill (patch523_skill_book).
func _exact_native_goods(binding: Dictionary, item_class_id: int) -> Dictionary:
	var record: Dictionary = binding.get("record", {})
	# A pre-November Inven name row bound to this ItemClass with exactly its
	# 523 name (source523_cash_packages.inven_twin_target), equipment included: the 523 supplier issues the 523 item
	# (equipment as a +0 physical instance) under "<name> · 원본#<id>"
	# (user principle 2026-12-08 "원본대로, 자체 데이터 경로 없음"). Before,
	# NPC merchants sold e.g. 장검 (각인) #929 and 마법 방어 투구 (각인) #912
	# under the bare Inven name, which the load migration treats as a legacy key.
	var twin: Dictionary = CashPackages.inven_twin_target(world, item_class_id, record)
	if not twin.is_empty():
		var supplied: Dictionary = _native_supply_binding(item_class_id, 1)
		if supplied.get("name") == twin.name:
			supplied["exact_native"] = true
			return supplied
	if EXACT_GRANT.item_class_id(world, str(binding.get("name", "")), record, item_class_id) != item_class_id: return {}
	var native: Dictionary = _native_supply_binding(item_class_id, 1)
	if native.is_empty() or native.get("native_equipment", false): return {}
	if record.get("source") == "twilight-shop523-book":
		var profile: Dictionary = preload("res://scripts/loot/current523_native_stack.gd").profile(native.get("record", {}))
		if profile.get("kind") != "skill_book" or int(profile.get("spec", {}).get("card_id", -1)) != int(SkillBooks.contract(item_class_id).get("card_id", -2)): return {}
	native["exact_native"] = true
	return native

## Stages paying `amount` of the receipted original stacks named `name`
## (oldest physical IDs first; locked stacks are not used): the shared
## current523_native_stack debit with its use ledger, or the refusal.
## `only` names one receipt to debit (a sale from that bag slot).
func native_debit(name: String, amount: int, only: String = "") -> Dictionary:
	var STACK: Script = preload("res://scripts/loot/current523_native_stack.gd")
	var ids: Array = []
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if not only.is_empty() and str(uid) != only: continue
		if entry is Dictionary and entry.get("name") == name and entry.has(STACK.RECEIPT) and not world._item_locked(name, str(uid)): ids.append(str(uid))
	ids.sort()
	var left: int = amount
	var requests: Array = []
	for uid: String in ids:
		if left <= 0: break
		var owned: Dictionary = STACK.proof(world, uid)
		if owned.is_empty(): return fail("원본 물리 소유·잔량 증명 불일치")
		var take: int = mini(left, int(owned.remaining))
		if take < 1: continue
		requests.append({"physical_id":uid,"quantity":take,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-take,"source_native_stack_receipt":owned.receipt.duplicate(true)})
		left -= take
	if left > 0 or requests.is_empty(): return fail("구매 재화가 부족합니다")
	var staged: Dictionary = STACK.stage_debit(world, requests, true)
	if not staged.get("ok", false): return fail(str(staged.get("reason", staged.get("error", "원본 재화 차감 확인 필요"))))
	return staged

## The physical table a shop transaction stages from. A trade only adds new
## entries or removes one, so the table is new and every untouched entry is the
## live one: deep-copying each record of the bag, comparing the copies with the
## live records and trimming them again was most of a purchase (PC 140-160 ms
## with a 240-item bag).
func _staged_table() -> Dictionary:
	return world.item_instances.duplicate(false)

func _grant(goods: Array, inventory: Dictionary, gold: int, instances: Dictionary, next_id: int, market_order: bool = false) -> Dictionary:
	for token: Dictionary in goods:
		if not integer(token.get("amount")) or int(token.amount) < 1: return fail("지급 수량 오류")
		var binding: Dictionary = {}
		if not token.get("native_supply",false):
			var resolved: Dictionary = _resolve(token, true, inventory, gold)
			if not resolved.ok: return resolved
			binding = resolved.binding
		# Older pending orders can predate the physical binding. Resolve their
		# actual item at claim time as well as honoring already quoted variants.
		var received_id: int = int(binding.get("record",{}).get("source_item_class_id", 0))
		var old_material_order: bool = binding.get("native_supply",false) and ((received_id == 117544 and not legacy_powder_key.is_empty()) \
			or legacy_material_keys.has(received_id) or (int(token.unit_id) == 4 and legacy_restoration_keys.has(received_id)))
		var period_order: bool = binding.get("native_supply",false) and PERIOD.TARGETS.has(received_id)
		var shared_box: bool = market_order and int(token.unit_id) == 4 and received_id == int(token.class_id) \
			and binding.get("record",{}).get("source") == CashPackages.TAG \
			and token.get("bless_raw",1) == 1 and token.get("enchant",0) == 0 \
			and not CashPackages.shared_inventory_package(world,received_id).is_empty()
		# An older order (no native_supply mark) whose bound item now resolves
		# to that 523 item is issued the same way, never as a bare name balance.
		# The same holds for an order whose goods resolve to the shared 523
		# supplier itself (native_supply) without the quote's mark.
		var exact_order: bool = (binding.get("exact_native",false) or binding.get("native_supply",false)) and int(token.unit_id) == 4 and received_id == int(token.class_id)
		if token.get("native_supply",false) or old_material_order or period_order or shared_box or exact_order:
			var item_id: int = received_id if old_material_order or (period_order and int(token.unit_id)!=4) else int(token.class_id)
			if legacy_restoration_keys.has(item_id):
				if token.get("bless_raw",1) != 1 or token.get("enchant",0) != 0: return fail("회복제 주문의 축복·강화 상태 확인 필요 · 보관함 주문 유지")
				var original: Dictionary = Restoration.SOURCE.row("ItemClass",item_id)
				if restoration_stock_count(item_id,inventory) > int(original.get("MaxStackAmount",0)) - int(token.amount):
					return fail("원본 단일 스택 수량 한도 초과 · 보관함 주문 유지")
			var issued: Dictionary=preload("res://scripts/loot/patch523_stage_view.gd").stage_one(world,inventory,instances,gold,item_id,int(token.amount),int(token.get("bless_raw",1)),{"kind":"source523_npc_merchant","item_class_id":item_id},true)
			if not issued.get("ok",false):return fail(str(issued.get("error","원본 지급 실패")))
			inventory=issued.overrides.inventory;instances=issued.overrides.item_instances;gold=int(issued.overrides.gold)
			continue
		var amount: int = int(token.amount)
		if binding.get("gold", false):
			if gold > LIMIT - amount: return fail("아데나 보유 범위 초과")
			gold += amount
		else:
			var name: String = str(binding.name)
			if int(inventory.get(name, 0)) > LIMIT - amount: return fail("아이템 보유 범위 초과")
			var record: Dictionary = binding.get("record", {})
			var stack_limit: int = int(record.get("source_max_stack",0))
			if stack_limit>0 and int(inventory.get(name,0))>stack_limit-amount:return fail("원본 단일 스택 수량 한도 초과 · 보관함 주문 유지")
			inventory[name] = int(inventory.get(name, 0)) + amount
			if not world._enhancement_kind_for_record(record).is_empty():
				if amount > BOUND_EQUIPMENT_GRANT_LIMIT: return fail("한 번에 수령할 장비가 너무 많습니다")
				for unused: int in range(amount):
					while instances.has(str(next_id)): next_id += 1
					if next_id >= LIMIT: return fail("장비 개체 번호 범위 초과")
					instances[str(next_id)] = {"name":name,"level":0,"element":"","element_level":0,"record":record.duplicate(true),"sourceId":str(record.get("sourceId", ""))}
					next_id += 1
	var policy = _carry()
	var weight: int=policy.total(inventory,world.item_weight_index)
	if weight>int(world._carrying_capacity())*int(policy.scale):return fail("무게 한도 초과 · 보관함 주문은 유지됩니다")
	# Check the final rows before claiming the order. Native receipts can
	# share one stack, while each equipment instance needs its own slot.
	var hud: Variant=world.get("hud")
	var bag: Variant=hud.get("lineage_inventory_ui") if is_instance_valid(hud) else null
	if is_instance_valid(bag):
		var preferences: Variant=world.get("ui_preferences")
		var locks: Dictionary=preferences.get("item_locks",{}) if preferences is Dictionary else {}
		if not bag.purchase_fits_slots(inventory,instances,locks):
			# Pickups may already exceed the readout. Preserve transactions
			# that keep or reduce those rows, including stack and wallet grants.
			var before: int=bag._project_entries(world.inventory,world.item_instances,locks,{},{}).size()
			var after: int=bag._project_entries(inventory,instances,locks,{},{}).size()
			if after>before:return fail("가방 공간 부족 · 보관함 주문은 유지됩니다")
	return {"ok":true,"inventory":inventory,"gold":gold,"instances":instances,"next_id":next_id,"weight_units":weight}

## Manual previews read the published bag total. A claim can commit while the
## merchant is still open and before its caller repaints the HUD. Reuse the
## exact weight already checked by _grant, only after a successful save.
func _publish_granted_weight(units: int) -> void:
	if units<0 or not world.has_method("_inventory_weight_units") or not is_instance_valid(world.hud):return
	var sheet: Dictionary=world.hud.character_state
	if not sheet.has("carried_points"):return
	var policy = _carry()
	sheet["carried_points"]=float(units)/policy.scale
	sheet["current_weight"]=policy.points(units)
	sheet["inventory_weight"]=sheet.current_weight

func claim(order_id: String) -> Dictionary:
	var started: Dictionary = _start()
	if not started.ok: return started
	var order: Dictionary = state.orders.get(order_id, {})
	if order.is_empty() or order.get("status") != "pending": _busy = false; return fail("미수령 주문이 아닙니다")
	if order.pack_sha256 != catalog.loaded_sha256: _busy = false; return fail("구매 당시 원본 팩을 확인할 수 없습니다 · 주문 보존")
	if order.has("source_input_identity") and not Exact.same(order.source_input_identity,catalog.get("model_input_identity")):
		_busy=false
		return fail("구매 당시 실제 원본/팩 입력 정체가 다릅니다 · 미수령 주문 보존")
	if order.has("source_npc_input_identity") and not Exact.same(order.source_npc_input_identity,npc_definitions.input_identity):
		_busy=false
		return fail("구매 당시 NPC 입력 정체가 다릅니다 · 주문과 지불 이력 보존")
	var granted: Dictionary = _grant(order.goods, world.inventory.duplicate(true), int(world.gold), _staged_table(), int(world.next_item_instance_id), order.kind == "market")
	if not granted.ok: _busy = false; return granted
	var next: Dictionary = export_state()
	next.orders[order_id].status = "claimed"
	next.orders[order_id].claimed_at = _now()
	if order.kind=="market":_activate_cumulative(next, int(order.offer_id))
	var result: Dictionary = _commit(next, granted.inventory, int(granted.gold), granted.instances, int(granted.next_id))
	if result.ok:
		_publish_granted_weight(granted.weight_units)
		result["reason"] = "보관함 수령 완료"
	return result

func _event(id: int) -> Dictionary:
	var event: Dictionary = catalog.record("CumulativePurchase", id)
	if event.is_empty(): return fail("누적 보상 정의 없음")
	var window: Dictionary = _window(catalog.record("DateTimes_Korean", int(event.StartTimeID)), catalog.record("DateTimes_Korean", int(event.EndTimeID)))
	if not window.ok: return window
	var server: Dictionary = _server([] if int(event.ServerLimitsetID) == 0 else [int(event.ServerLimitsetID)])
	if not server.ok: return server
	if calendar_offset_minutes == null: return fail("누적 보상 시간 기준 미확정")
	return {"ok":true,"event":event,"day":_period(61,_now(),5),"week":_period(11311,_now(),5)}

func _activate_cumulative(next: Dictionary, purchase_id: int) -> void:
	if not daily_purchase_ids.has(purchase_id): return
	for event: Dictionary in catalog.rows("CumulativePurchase"):
		var active: Dictionary = _event(int(event.ID))
		if not active.ok: continue
		var key: String = "%d:%s" % [int(event.ID),active.week]
		if not next.cumulative.has(key): next.cumulative[key] = {"days":{},"claims":{}}
		next.cumulative[key].days[active.day] = true

func cumulative_view(id: int) -> Dictionary:
	var ready: Dictionary = _ready_for_action()
	if not ready.ok: return ready
	var active: Dictionary = _event(id)
	if not active.ok: return active
	var key: String = "%d:%s" % [id,active.week]
	var progress: Dictionary = state.cumulative.get(key, {"days":{},"claims":{}})
	active["activated_days"] = progress.days.size()
	active["claims"] = progress.claims.duplicate(true)
	return active

func cumulative_quote(id: int, step: int) -> Dictionary:
	var ready: Dictionary = _ready_for_action()
	if not ready.ok: return ready
	return _cumulative_plan(id, step)

func _cumulative_plan(id: int, step: int) -> Dictionary:
	if step < 0 or step > 6: return fail("누적 보상 단계 오류")
	var active: Dictionary = _event(id)
	if not active.ok: return active
	var key: String = "%d:%s" % [id,active.week]
	var progress: Dictionary = state.cumulative.get(key, {"days":{},"claims":{}})
	var claim_key: String = "daily:" + str(active.day) if step == 0 else "step:%d" % step
	if progress.claims.has(claim_key): return fail("이미 수령한 보상입니다")
	var reward_id: int = int(active.event.DailyRewardID) if step == 0 else 0
	if step > 0:
		if progress.days.size() < step: return fail("누적 구매 활성 일수가 부족합니다")
		for row: Dictionary in catalog.rows("CumulativePurchaseStep"):
			if int(row.CumulativePurchaseID) == id and int(row.Step) == step: reward_id = int(row.RewardID)
	var reward: Dictionary = catalog.record("Reward", reward_id)
	if reward.is_empty() or int(reward.get("RewardTypeID", 0)) != 2 or reward.get("ClanOnly", false) or reward.get("UseImmediately", false) or int(reward.get("CharacterClassID", 0)) != 0:
		return fail("누적 보상의 지급 조건 미해석")
	var goods: Array = [_token(4,int(reward.RewardClassID),int(reward.Amount))]
	var granted: Dictionary = _grant(goods, world.inventory.duplicate(true), int(world.gold), _staged_table(), int(world.next_item_instance_id))
	if not granted.ok: return granted
	return {"ok":true,"key":key,"claim_key":claim_key,"granted":granted}

func claim_cumulative(id: int, step: int) -> Dictionary:
	var started: Dictionary = _start()
	if not started.ok: return started
	var plan: Dictionary = _cumulative_plan(id, step)
	if not plan.ok: _busy = false; return plan
	var granted: Dictionary = plan.granted
	var next: Dictionary = export_state()
	if not next.cumulative.has(plan.key): next.cumulative[plan.key] = {"days":{},"claims":{}}
	next.cumulative[plan.key].claims[plan.claim_key] = true
	var result: Dictionary = _commit(next, granted.inventory, int(granted.gold), granted.instances, int(granted.next_id))
	if result.ok:
		_publish_granted_weight(granted.weight_units)
		result["reason"] = "누적 보상 수령 완료"
	return result

func quote_inventory_ticket(item_key: String, selection: Dictionary = {}, physical_id: String = "") -> Dictionary:
	return inventory_tickets.quote(item_key,selection,false,physical_id)

func use_inventory_ticket(item_key: String, selection: Dictionary = {}, physical_id: String = "") -> Dictionary:
	var result: Dictionary=inventory_tickets.use_ticket(item_key,selection,physical_id)
	result["handled"]=InventoryTickets.claims(world._find_catalog_item_record(item_key))
	return result

func try_use_inventory_ticket(item_key: String, physical_id: String = "") -> bool:
	if not InventoryTickets.claims(world._find_catalog_item_record(item_key)):return false
	var result: Dictionary=use_inventory_ticket(item_key,{},physical_id)
	var text: String=str(result.get("message",result.get("reason","티켓 처리 결과 확인 필요")))
	# A ticket refused while a card result is still open ("카드 결과 연출 중 ·
	# 티켓 보존") is shown over that window, not held like a grant line.
	if not result.get("ok",false) and world.hud.has_method("is_card_reveal_busy") and world.hud.is_card_reveal_busy() and world.hud.has_method("show_reveal_refusal"):
		world.hud.show_reveal_refusal(text)
	else:
		world.hud.show_message(text)
	return true
