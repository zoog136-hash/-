extends RefCounted
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Selected-item cart automation. World remains the only persistence authority.
const KEY: String = "inventory_automation"
const BUYBACK = preload("res://scripts/shop/local_buyback.gd")
const STORAGE = preload("res://scripts/warehouse/local_warehouse.gd")
const SOURCE_RULES = preload("res://scripts/warehouse/inventory_source523.gd")
const EQUIPMENT_CATEGORIES = preload("res://scripts/warehouse/equipment_category_selection.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const HELD_TRADE = preload("res://scripts/quests/quest_held_trade523.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const BLESSED_STACKS = preload("res://scripts/loot/patch523_monster_drops.gd")
var equipment_categories = EQUIPMENT_CATEGORIES.new()
var source_rules = SOURCE_RULES.new()
var maintenance = MAINTENANCE.new()
var world: Node
var state: Dictionary = {"version":1,"deposit":[],"sell":[]}
var busy: bool = false
## Saved with the rules once the player has agreed that they also sell stacks
## with a receipt and dropped 523 gear (auto_sale_question.gd). Rules saved by
## an earlier version have no such field: they keep selling what they sold.
const CONFIRMED: String = "sell_confirmed"
const UNCONFIRMED: String = "자동 판매 확인 전이라 판매하지 않습니다"
## [save path, character ID]: the question was already shown in town. The
## characters of one account share one save file; one without an account has "".
static var _asked: Dictionary = {}
var _next_ask_ms: int = 0
var _save_path: String = ""

func _init() -> void:
	equipment_categories.configure(self)
	maintenance.configure(self)

func configure(host: Node) -> void:
	world = host
	source_rules.load_file(SOURCE_RULES.configured_file())
	maintenance.configure(self)

func refresh_catalog() -> Dictionary:
	if world == null or not world.get("catalog_db") is Dictionary: return {}
	# Items are registered from the original 523 definition tables at boot;
	# the former drop-ZIP payload reader was retired 2026-12-10.
	var lookup: Callable = Callable(world,"source_item_definition") if world.has_method("source_item_definition") else Callable()
	return source_rules.registered_status(world.catalog_db.get("아이템",[]), lookup)

## A held name's item record. Blessed/cursed stacks ("<name> · 축복"/" · 저주")
## are not catalog rows: their record is the original variant of the
## registered base row (patch523_monster_drops.bless_stack_record), the same
## lookup the bag and warehouse use.
func item_record(name: String) -> Dictionary:
	var record: Dictionary = world._find_catalog_item_record(name)
	if record.is_empty(): record = BLESSED_STACKS.bless_stack_record(name, Callable(world, "_find_catalog_item_record"))
	return record

static func valid(raw: Variant) -> bool:
	if not raw is Dictionary: return false
	if raw.get("version", 1) != 1: return false
	if raw.has("source_only") and not raw.source_only is bool: return false
	if raw.has(CONFIRMED) and not raw[CONFIRMED] is bool: return false
	var prices: Variant = raw.get("native_prices",{})
	if not prices is Dictionary or prices.size() > 256: return false
	for id: Variant in prices:
		if not id is String or not id.is_valid_int() or int(id) <= 0: return false
		if not SOURCE_RULES._integer(prices[id]) or prices[id] < 0 or prices[id] > 1000000000: return false
	if not MAINTENANCE.valid(raw.get("maintenance",{})): return false
	if not EQUIPMENT_CATEGORIES.valid(raw.get("equipment_category",{})): return false
	for mode: String in ["deposit", "sell"]:
		var rules: Variant = raw.get(mode, [])
		if not rules is Array or rules.size() > 256: return false
		var seen: Dictionary = {}
		for rule: Variant in rules:
			if not rule is Dictionary: return false
			if not rule.get("name") is String or rule.name.is_empty(): return false
			if not rule.get("id", "") is String or not rule.get("identity") is String: return false
			if rule.identity.length() != 64 or not str(rule.identity).is_valid_hex_number(): return false
			var keep: Variant = rule.get("keep", 0)
			if not (keep is int or keep is float) or not is_finite(float(keep)) or float(keep) != floor(float(keep)) or keep < 0 or keep > STORAGE.MAX_STORED: return false
			var reference: String = str(rule.name) + "@@@" + str(rule.get("id", ""))
			if seen.has(reference): return false
			seen[reference] = true
	return true

func restore(raw: Variant) -> void:
	state = (raw as Dictionary).duplicate(true) if valid(raw) else {"version":1,"deposit":[],"sell":[]}
	state["version"] = 1
	for mode: String in ["deposit", "sell"]:
		if not state.has(mode): state[mode] = []
		for rule: Dictionary in state[mode]: rule["keep"] = int(rule.get("keep",0))
	_save_path = ""
	maintenance.on_restore()

static func _canonical(value: Variant) -> Variant:
	# JSON restores numbers as float. Integral metadata must keep its identity
	# across a legitimate save/load without concealing real equipment changes.
	if value is float and is_finite(value) and absf(value) <= 9007199254740991.0 and value == floor(value): return int(value)
	if value is Array:
		var out: Array = []
		for entry: Variant in value: out.append(_canonical(entry))
		return out
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value: out[key] = _canonical(value[key])
		return out
	return value

func _identity(name: String, id: String) -> String:
	var record: Dictionary = item_record(name)
	var physical: Dictionary = world.item_instances.get(id, {}) if id != "" else {}
	return JSON.stringify(_canonical([record, physical])).sha256_text()

func _protected(name: String, id: String, mode: String = "deposit") -> bool:
	if world._item_locked(name, "") or world._item_locked(name, id): return true
	if id != "" and (STORAGE.equipped_id(world.equipped_items, id) or world.has_method("_is_instance_equipped") and world._is_instance_equipped(id)): return true
	# Held reward gear: sale_quote decides, and only for a piece the player
	# registered by its own ID (set_target); no category or name rule picks it.
	if mode == "sell" and HELD_TRADE.is_gear(world, name, id): return false
	var record: Dictionary = item_record(name)
	if name == "아데나" or record.is_empty() or bool(record.get("quest_item", false)) or bool(record.get("source_test_item",false)): return true
	var native: Dictionary = source_rules.resolve(record,world.item_instances.get(id,{}) if id != "" else {})
	if not native.is_empty():
		if native.item.virtual or native.item.test_item or native.item.currency: return true
		if mode == "deposit" and not native.item.is_storable: return true
	var custom: Dictionary = world.item_instances.get(id, {}).get("record", {}) if id != "" else {}
	if bool(custom.get("quest_item", false)): return true
	if mode == "deposit":
		# The same answer as storing by hand (world._warehouse_refusal).
		if world.has_method("_warehouse_record_deposit_blocked") and world._warehouse_record_deposit_blocked(record if custom.is_empty() else custom,int(world.item_instances.get(id,{}).get("level",0))): return true
		var record_full: Dictionary = NATIVE_FIELDS.full(record)
		var custom_full: Dictionary = NATIVE_FIELDS.full(custom)
		return (record.has("IsStorable") and not bool(record.IsStorable)) or (record_full.has("source_is_storable") and not bool(record_full.source_is_storable)) or (custom.has("IsStorable") and not bool(custom.IsStorable)) or (custom_full.has("source_is_storable") and not bool(custom_full.source_is_storable))
	return bool(custom.get("bound",false)) or not bool(custom.get("tradeable",true))

func contains(mode: String, name: String, id: String) -> bool:
	for rule: Dictionary in state.get(mode, []):
		if rule.name == name and rule.get("id", "") == id: return true
	return false

func set_target(mode: String, name: String, id: String, selected: bool, keep: int = 0) -> Dictionary:
	if busy or mode not in ["deposit", "sell"] or keep < 0 or keep > STORAGE.MAX_STORED:
		return {"ok":false,"reason":"자동 처리 설정이 유효하지 않습니다"}
	var next: Dictionary = state.duplicate(true)
	var rules: Array = next[mode]
	for index: int in range(rules.size()-1, -1, -1):
		if rules[index].name == name and rules[index].get("id", "") == id: rules.remove_at(index)
	if selected:
		if rules.size() >= 256 or _protected(name, id, mode) or int(world.inventory.get(name, 0)) <= 0:
			return {"ok":false,"reason":"보호 중이거나 소지하지 않은 아이템입니다"}
		var record: Dictionary = item_record(name)
		var gear: bool = str(world._enhancement_kind_for_record(record)) != "" or HELD_TRADE.is_gear(world, name, id)
		if gear != (id != "") or (gear and (not world.item_instances.has(id) or str(world.item_instances[id].get("name", "")) != name)):
			return {"ok":false,"reason":"장비를 하나 선택해주세요"}
		if mode == "sell":
			var refusal: String = sale_refusal(name,id)
			if not refusal.is_empty(): return {"ok":false,"reason":refusal}
			var quote: Dictionary = sale_quote(name,1,id,world.inventory,world.item_instances,world.gold)
			if not quote.get("ok", false): return quote
		if state.get("source_only",false):
			var resolved: Dictionary = source_rules.resolve(record,world.item_instances.get(id,{}) if id != "" else {})
			if not source_rules.eligible(resolved,mode): return {"ok":false,"reason":"자동으로 처리할 수 없는 아이템입니다"}
			var total: int = 0
			for rule: Dictionary in rules:
				if not source_rules.resolve(item_record(str(rule.name))).is_empty(): total += 1
			if mode == "sell" and total >= int(source_rules.document.get("auto_sell_max",40)): return {"ok":false,"reason":"원본 자동 판매 대상은 최대40개입니다"}
		rules.append({"name":name,"id":id,"keep":keep,"identity":_identity(name,id)})
	return save_settings(next)

func save_settings(next: Dictionary, preserve_maintenance: bool = false) -> Dictionary:
	if busy or not valid(next): return {"ok":false,"reason":"자동 처리 설정이 유효하지 않습니다"}
	_first_rules(next)
	sync_category_targets(next)
	if not preserve_maintenance and next.has("maintenance"):
		next.maintenance["armed"] = false
	# The removed automatic portal policy's field is never written again.
	if next.has("maintenance"): MAINTENANCE.strip_legacy(next.maintenance)
	busy = true
	var error: Error = world._save_game(true, {KEY:next})
	busy = false
	if error != OK: return {"ok":false,"reason":"설정 저장 실패 · 이전 설정 보존"}
	state = next
	if not preserve_maintenance: maintenance.reset_session()
	return {"ok":true}

## A sale list without rules needs no question, and the first rules the player
## then sets are the consent. A rule beside unconfirmed older ones is not.
func sale_confirmed(configuration: Dictionary = {}) -> bool:
	return bool((state if configuration.is_empty() else configuration).get(CONFIRMED,false)) or state.get("sell",[]).is_empty()

func _first_rules(next: Dictionary) -> void:
	if state.get("sell",[]).is_empty() and not next.get("sell",[]).is_empty(): next[CONFIRMED] = true

## What the question shows: each sale rule, what the bag holds of it and what
## the real sale would take now.
func sale_question() -> Dictionary:
	if sale_confirmed(): return {"ok":false}
	var agreed: Dictionary = state.duplicate(true)
	agreed[CONFIRMED] = true
	var plan: Dictionary = preview("sell",{},agreed)
	if not plan.get("ok",false): return plan
	var rows: Array = []
	for rule: Dictionary in state.sell:
		var id: String = str(rule.get("id",""))
		var row: Dictionary = {"name":rule.name,"id":id,"held":int(world.inventory.get(rule.name,0)) if id == "" else int(world.item_instances.has(id)),"quantity":0,"payment":0}
		for entry: Dictionary in plan.cart: if entry.name == rule.name and entry.id == id: row.merge({"quantity":entry.quantity,"payment":entry.payment},true)
		rows.append(row)
	return {"ok":true,"rows":rows,"payment":int(plan.payment),"rules":state.sell.duplicate(true)}

## The player agreed to `rules`, the list the question showed.
func confirm_sale(rules: Array) -> Dictionary:
	if state.sell.is_empty() or state.sell.any(func(rule: Dictionary) -> bool: return not rule in rules): return {"ok":false,"reason":"자동 판매 목록이 바뀌었습니다. 다시 확인해 주세요"}
	var next: Dictionary = state.duplicate(true)
	next[CONFIRMED] = true
	return save_settings(next,true)

func ask_in_town() -> void:
	if sale_confirmed() or Time.get_ticks_msec() < _next_ask_ms or not world.has_method("save_path"): return
	_next_ask_ms = Time.get_ticks_msec()+1000
	var character: Array = asked_key()
	if not _asked.has(character) and load("res://scripts/ui/auto_sale_question.gd").ask_in_town(world): _asked[character] = true

func asked_key() -> Array:
	if _save_path.is_empty(): _save_path = world.save_path() # Waits for a running save: once.
	return [_save_path,str(preload("res://scripts/characters/account_store.gd").session.get("id",""))]

func clear(mode: String) -> Dictionary:
	if busy or mode not in ["deposit", "sell"]: return {"ok":false}
	var next: Dictionary = state.duplicate(true)
	next[mode] = []
	return save_settings(next)

func set_source_only(enabled: bool) -> Dictionary:
	if enabled and source_rules.document.is_empty(): return {"ok":false,"reason":source_rules.problem}
	var next: Dictionary = state.duplicate(true)
	next["source_only"] = enabled
	return save_settings(next)

## A self-set sale price is no longer taken (audit #1539): the original
## BuyList price is the only price. A saved "native_prices" value stays in the
## save untouched and is not read.
func set_native_price(_id: String, _price: int) -> Dictionary:
	return {"ok":false,"reason":"판매 가격은 바꿀 수 없습니다"}

## The units of `name` a rule may move: `legacy` without a receipt, and the
## free receipted stacks, smallest first. Each kind has its own owner: the
## count alone for `legacy`, the stack's receipt and use ledger for the rest
## (current523_native_stack). Locked and ranked stacks stay.
func _owned_units(name: String, inventory: Dictionary, physical: Dictionary, deposit: bool, receipts: bool = true) -> Dictionary:
	var ids: Array = physical.keys().filter(func(id: Variant) -> bool: return physical[id] is Dictionary and physical[id].get("name") == name and physical[id].has(STACK.RECEIPT))
	if ids.is_empty(): return {"legacy":int(inventory.get(name,0)),"stacks":[],"count":int(inventory.get(name,0))}
	var stacks: Array = []
	var count: int = STACK.warehouse_legacy_quantity(world,name,inventory.get(name,0),physical,ids,deposit)
	var result: Dictionary = {"legacy":count,"stacks":stacks}
	if not receipts: return result.merged({"count":count})
	for id: String in ids:
		var entry: Dictionary = physical[id]
		if entry.has(STACK.TOKEN_RANK) or world._item_locked(name,id) or world._is_instance_equipped(id) or STACK.ammo_worn(world,name): continue
		var owned: Dictionary = STACK.proof_entry(entry,id)
		if owned.is_empty() or not (_depositable(name,id,owned) if deposit else _sellable_stack(name,id,owned)): continue
		stacks.append({"id":id,"owned":owned})
		count += int(owned.remaining)
	stacks.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return one.id < two.id if int(one.owned.remaining) == int(two.owned.remaining) else int(one.owned.remaining) < int(two.owned.remaining))
	result["count"] = count
	return result

func _depositable(name: String, id: String, owned: Dictionary) -> bool:
	return STACK.warehouse_storable(owned) and world._warehouse_refusal(name,"deposit",id).is_empty()

func _sellable_stack(name: String, id: String, owned: Dictionary) -> bool:
	return BLESSED_STACKS.deadline_problem(owned.record,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))).is_empty() and sale_refusal(name,id).is_empty()

## Whole stacks move with this plan's save. The part of one more stack (a rule
## that keeps some) is split off by its owner right after, in its own save, as
## 모두 맡기기 does; until then it counts as still in the bag.
func _store_stacks(name: String, stacks: Array, amount: int, inventory: Dictionary, physical: Dictionary, storage: RefCounted, splits: Array) -> void:
	for stack: Dictionary in stacks:
		var whole: int = int(stack.owned.remaining)
		if amount < whole: continue
		storage.instances[stack.id] = physical[stack.id]
		physical.erase(stack.id)
		storage.stacks[name] = int(storage.stacks.get(name,0)) + whole
		inventory[name] = int(inventory[name]) - whole
		if int(inventory[name]) == 0: inventory.erase(name)
		amount -= whole
	if amount < 1: return
	for stack: Dictionary in stacks:
		if physical.has(stack.id):
			splits.append({"name":name,"id":stack.id,"quantity":amount})
			return

func _debit_requests(stacks: Array, amount: int) -> Array:
	var requests: Array = []
	for stack: Dictionary in stacks:
		var take: int = mini(amount,int(stack.owned.remaining))
		if take < 1: break
		requests.append({"physical_id":stack.id,"quantity":take,"expected_quantity":stack.owned.remaining,"expected_remaining":int(stack.owned.remaining)-take,"source_native_stack_receipt":stack.owned.receipt.duplicate(true)})
		amount -= take
	return requests

## The merchant list's decision (sellable523.gd): what an NPC would not take by
## hand, automatic and schedule sale do not take either. An item he buys for
## diamonds is sold by hand only (user decision 2026-12-24, a TWILIGHT choice):
## automatic sale pays adena. A rule saved earlier stays and sells nothing.
const DIAMOND_BY_HAND: String = "상인이 다이아로 매입하는 아이템은 자동으로 팔지 않습니다 · 상인에게 직접 판매하세요"
var _diamonds: RefCounted = null
func sale_refusal(name: String, id: String) -> String:
	if not world.has_method("_is_instance_equipped"): return "" # A test host without the world's marks.
	if _diamonds == null: _diamonds = preload("res://scripts/exchange/hero_buyback523.gd").new()
	var decision: Dictionary = preload("res://scripts/shop/sellable523.gd").decide(world,{"name":name,"instance_id":id},_diamonds,true)
	if decision.ok and decision.route == "diamond": return DIAMOND_BY_HAND
	return "" if decision.ok else (str(decision.reason) if not str(decision.reason).is_empty() else "판매할 수 없는 아이템입니다")

func sale_quote(name: String, quantity: int, id: String, inventory: Dictionary, physical: Dictionary, wallet: int, enforce_selection: bool = true) -> Dictionary:
	# Quest gear, held or ordinary: the NPC's own answer (adena, BuyList, +0).
	if HELD_TRADE.is_gear(world, name, id) or HELD_TRADE.from_quest(world, id):
		if enforce_selection and state.get("source_only",false): return {"ok":false,"reason":"원본 자동 판매 대상이 아닙니다"}
		if not physical.has(id) or physical[id].get("name") != name or int(physical[id].get("source_reward_quantity",1)) != 1: return {"ok":false,"reason":"판매할 장비 개체를 찾지 못했습니다"}
		var held: Dictionary = world.source_shop.sale_quote(name,quantity,id)
		if not held.ok: return held
		if wallet < 0 or wallet > BUYBACK.MAX_WALLET - int(held.payment): return {"ok":false,"reason":"판매 금액이 허용 범위를 초과합니다"}
		return {"ok":true,"item_name":name,"quantity":1,"instance_id":id,"enhancement":0,"payment":int(held.payment),"unit_price":int(held.unit),"price_basis":str(held.price_basis),"buy_row":int(held.buy_row)}
	var record: Dictionary = item_record(name)
	if bool(record.get("source_test_item",false)): return {"ok":false,"reason":"원본 시험용 아이템은 매입하지 않습니다"}
	var resolved: Dictionary = source_rules.resolve(record,physical.get(id,{}) if id != "" else {})
	if not resolved.is_empty() and (resolved.item.virtual or resolved.item.test_item or resolved.item.currency):
		return {"ok":false,"reason":"원본 범주 선택자·시험용·재화 아이템은 매입하지 않습니다"}
	# Original BuyList only (audit #1539): the original buys only the items of
	# MerchantGoods DialogActionTypeID 2 (BuyList, 1,340 rows), at ItemClass.Cost
	# × Percentage / 100 × Amount (source523_shop_runtime.buy_list_price). An item
	# it does not list is refused here, on the sale screen and in automatic
	# selling; the old TWILIGHT grade price (local_buyback GRADE_BUYBACK,
	# "TWILIGHT 기존 매입가") and the 자체 매입값 no longer price a sale.
	var original: Dictionary = original_buy_price(record,id,physical)
	if not original.get("ok",false): return {"ok":false,"reason":str(original.get("reason","원본 매입 대상이 아닙니다"))}
	var quote: Dictionary
	if not resolved.is_empty() and source_rules.eligible(resolved,"sell"):
		quote = source_rules.quote(record,name,quantity,id,inventory,physical,world.equipped_items,wallet,original)
	else:
		if enforce_selection and state.get("source_only",false): return {"ok":false,"reason":"원본 자동 판매 대상이 아닙니다"}
		# Most 523 items are not in the older loot table: their own record.
		var known: Dictionary = world.loot_catalog.get("by_name",{})
		quote = BUYBACK.quote(name,quantity,id,inventory,known if known.has(name) or record.is_empty() else {name:record},physical,world.equipped_items,wallet)
	return _original_priced(quote,original,quantity,wallet)

## The class and bless of an owned item (a physical `id` entry's own record
## first) -> its original BuyList price, or the refusal.
func original_buy_price(record: Dictionary, id: String, physical: Dictionary) -> Dictionary:
	var shop: Variant = world.get("source_shop")
	if shop == null or not shop.has_method("buy_list_price"): return {"ok":false,"reason":"원본 매입 목록을 읽을 수 없어 판매하지 않습니다"}
	var owned: Dictionary = record
	var entry: Variant = physical.get(id,{}) if id != "" else {}
	if entry is Dictionary and entry.get("record") is Dictionary and not (entry.record as Dictionary).is_empty(): owned = entry.record
	var class_id: int = int(owned.get("source_item_class_id",0))
	if class_id <= 0 and str(owned.get("sourceId","")).is_valid_int(): class_id = int(str(owned.sourceId))
	# PR247's registered engraved shop stack names its ItemClass this way.
	if class_id <= 0 and owned.get("source") == "twilight-shop523-consumable": class_id = int(owned.get("source523_shop_item_id",0))
	return shop.buy_list_price(class_id,preload("res://scripts/shop/source523_shop_runtime.gd").owned_bless(owned,entry if entry is Dictionary else {}))

## A validated sale quote priced at the original BuyList unit. The original
## buys equipment at +0 only (BuyList rows are Enchant 0).
static func _original_priced(quote: Dictionary, original: Dictionary, quantity: int, wallet: int) -> Dictionary:
	if not quote.get("ok",false): return quote
	if int(quote.get("enhancement",0)) != 0: return {"ok":false,"reason":"원본 매입은 +0 장비만 받습니다"}
	var unit: int = int(original.unit)
	if unit <= 0 or quantity < 1 or unit > BUYBACK.MAX_WALLET / quantity or wallet > BUYBACK.MAX_WALLET - unit*quantity: return {"ok":false,"reason":"판매 금액이 허용 범위를 초과합니다"}
	var priced: Dictionary = quote.duplicate()
	priced["unit_price"] = unit
	priced["payment"] = unit*quantity
	priced["price_basis"] = str(original.price_basis)
	priced["buy_row"] = int(original.row.get("ID",0))
	return priced

func _stamp(mode: String) -> String:
	var identities: Array = []
	var rules: Array = state.get(mode,[]) if mode in ["deposit","sell"] else []
	for rule: Dictionary in rules: identities.append(_identity(str(rule.name), str(rule.get("id", ""))))
	return JSON.stringify([mode,state,world.inventory,world.item_instances,world.equipped_items,world.ui_preferences.get("item_locks",{}),world.warehouse.snapshot(),world.gold,identities,source_rules.fingerprint()]).sha256_text()

## Names a running plan leaves in the bag (the schedule's way back).
var held_names: Array[String] = []
## How many of a name the running schedule keeps in the bag (name -> count).
var held_counts: Dictionary = {}

## `splits`: parts of receipted stacks an earlier deposit plan of the same
## transaction (maintenance) moves after the save.
func preview(mode: String, base: Dictionary = {}, configuration: Dictionary = {}, splits: Array = []) -> Dictionary:
	if busy or mode not in ["deposit", "sell"]: return {"ok":false,"reason":"자동 처리 요청이 유효하지 않습니다"}
	var working: Dictionary = state if configuration.is_empty() else configuration
	if not valid(working): return {"ok":false,"reason":"자동 처리 설정이 유효하지 않습니다"}
	var inventory: Dictionary = base.get("inventory",world.inventory).duplicate(true)
	var physical: Dictionary = base.get("item_instances",world.item_instances).duplicate(true)
	var storage = STORAGE.new()
	var stored: Dictionary = base.get("warehouse",world.warehouse.snapshot())
	storage.restore(stored)
	if JSON.stringify(_canonical(storage.snapshot())) != JSON.stringify(_canonical(stored)): return {"ok":false,"reason":"창고 상태를 확인해주세요"}
	var wallet: int = int(base.get("gold",world.gold))
	var cart: Array[Dictionary] = []
	var skipped: Array[String] = []
	var remaining: Array = []
	var debits: Array = []
	var parts: Array = splits.duplicate()
	var confirmed: bool = mode != "sell" or sale_confirmed(working)
	for rule: Dictionary in working.get(mode, []):
		var name: String = rule.name
		var id: String = rule.get("id", "")
		var available: int = int(inventory.get(name, 0))
		if available <= 0 or (id != "" and not physical.has(id)):
			# Consumed physical targets must never select a different item of the same name.
			if id == "": remaining.append(rule.duplicate(true))
			continue
		remaining.append(rule.duplicate(true))
		if name in held_names:
			skipped.append(name + " · 사냥터로 돌아갈 때 사용")
			continue
		if _protected(name,id,mode) or _identity(name,id) != str(rule.identity):
			skipped.append(name + " · 보호 중 또는 아이템 정보 변경")
			continue
		if working.get("source_only",false) and not source_rules.eligible(source_rules.resolve(item_record(name),physical.get(id,{}) if id != "" else {}),mode):
			skipped.append(name+" · 원본 대상·축복 상태 불일치")
			continue
		var count: int = 1 if id != "" else maxi(0,available-maxi(int(rule.get("keep",0)),int(held_counts.get(name,0))))
		if id != "" and int(rule.get("keep",0)) > 0: count = 0
		if count == 0: continue
		if mode == "sell":
			var refusal: String = sale_refusal(name,id)
			if not refusal.is_empty():
				skipped.append(name + " · " + refusal)
				continue
			if not confirmed and id != "" and not world.loot_catalog.get("by_name",{}).has(name) and not HELD_TRADE.is_gear(world,name,id) and not HELD_TRADE.from_quest(world,id):
				skipped.append(name + " · " + UNCONFIRMED)
				continue
		var units: Dictionary = {}
		if id == "":
			if splits.any(func(part: Dictionary) -> bool: return part.name == name):
				skipped.append(name + " · 일부를 창고에 맡기는 중 · 남은 수량은 다음에 판매")
				continue
			units = _owned_units(name,inventory,physical,mode == "deposit",confirmed)
			if not confirmed and count > int(units.count): skipped.append(name + " · " + UNCONFIRMED)
			count = mini(count,int(units.count))
			if count < 1 and not confirmed: continue
			if count < 1:
				skipped.append(name + (" · 판매할 수 있는 묶음이 없습니다" if mode == "sell" else " · 맡길 수 있는 묶음이 없습니다"))
				continue
		if count > STORAGE.MAX_STORED: return {"ok":false,"reason":"소지 수량 범위를 확인해주세요"}
		var before: int = wallet
		var price_basis: String = ""
		var result: Dictionary
		if mode == "sell":
			var quote: Dictionary = sale_quote(name,count,id,inventory,physical,wallet,false)
			if not quote.get("ok",false): return {"ok":false,"reason":name+" · "+str(quote.get("reason","매입 불가"))}
			price_basis = str(quote.get("price_basis",""))
			result = BUYBACK.apply(quote,inventory,physical,wallet)
			if result.get("ok",false):
				wallet = int(result.wallet)
				if id == "": debits.append_array(_debit_requests(units.stacks,count-mini(count,int(units.legacy))))
		else:
			var plain: int = count if units.is_empty() or units.stacks.is_empty() else mini(count,int(units.legacy))
			result = {"ok":true} if plain == 0 else storage.store(name,plain,id,inventory,physical,world.equipped_items,id != "")
			if result.get("ok",false) and count > plain:
				if int(storage.stacks.get(name,0)) > STORAGE.MAX_STORED-(count-plain): result = {"ok":false,"reason":"기존 창고 저장 수량 한도 초과"}
				else: _store_stacks(name,units.stacks,count-plain,inventory,physical,storage,parts)
		if not result.get("ok",false): return {"ok":false,"reason":name+" · "+str(result.get("reason","처리 불가"))}
		cart.append({"name":name,"id":id,"quantity":count,"payment":wallet-before,"price_basis":price_basis,"mode":mode})
		if id != "": remaining.pop_back()
	var next: Dictionary = base.get(KEY,working).duplicate(true)
	next[mode] = remaining
	if mode == "sell":
		sync_category_targets(next)
		_first_rules(next)
	var override: Dictionary = {"inventory":inventory,"item_instances":physical,"warehouse":storage.snapshot(),"gold":wallet,KEY:next}
	if base.has("quest_state"): override["quest_state"] = base.quest_state
	if not debits.is_empty():
		# The stack owner books each unit sold against its receipt.
		var stage: Dictionary = STACK.stage_debit(world,debits,true)
		if not stage.get("ok",false): return {"ok":false,"reason":str(stage.get("reason",stage.get("message","아이템 수량을 확인할 수 없습니다")))}
		for request: Dictionary in debits:
			var sold: String = request.physical_id
			if stage.overrides.item_instances.has(sold): physical[sold] = stage.overrides.item_instances[sold]
			else: physical.erase(sold)
		override["consumable_state"] = stage.overrides.consumable_state
	var rewards: Array = cart.filter(func(row: Dictionary) -> bool: return row.mode == "sell" and str(row.name).begins_with(HELD_TRADE.PREFIX)).map(func(row: Dictionary) -> String: return str(row.id))
	if not rewards.is_empty():
		var ledger: Dictionary = HELD_TRADE.gear_ledger(world,rewards,base.get("quest_state",{}))
		if not ledger.ok: return ledger
		override["quest_state"] = ledger.state
		for row: Dictionary in cart:
			if int(inventory.get(row.name,0)) <= 0 and str(row.name).begins_with(HELD_TRADE.PREFIX): inventory.erase(row.name)
	return {"ok":true,"mode":mode,"stamp":_stamp(mode),"cart":cart,"skipped":skipped,"payment":wallet-int(base.get("gold",world.gold)),"override":override,"splits":parts}

static func sync_category_targets(next: Dictionary) -> void:
	if not next.has("equipment_category"): return
	var active: Dictionary = {}
	for rule: Dictionary in next.get("sell",[]):
		if rule.get("category_owner","") == EQUIPMENT_CATEGORIES.MARKER: active[str(rule.get("id",""))] = true
	var retained: Array = []
	for target: Dictionary in next.equipment_category.get("targets",[]):
		if active.has(str(target.id)): retained.append(target)
	next.equipment_category["targets"] = retained

func execute(mode: String, stamp: String) -> Dictionary:
	if busy or mode not in ["deposit", "sell"] or stamp.is_empty() or stamp != _stamp(mode):
		return {"ok":false,"reason":"소지품·설정이 변경되었습니다. 자동 담기를 다시 눌러주세요"}
	var plan: Dictionary = preview(mode)
	if not plan.get("ok",false): return plan
	if plan.cart.is_empty(): return {"ok":false,"reason":"처리할 아이템이 없습니다"}
	return commit_plan(plan)

func commit_plan(plan: Dictionary) -> Dictionary:
	if busy: return {"ok":false,"reason":"거래 처리 중입니다"}
	var staged: Dictionary = plan.override
	var arriving: bool = staged.warehouse.instances.keys().any(func(id: String) -> bool: return staged.warehouse.instances[id].has(STACK.RECEIPT) and not world.warehouse.instances.has(id))
	var native: bool = arriving or staged.has("consumable_state")
	if native and STACK.busy: return {"ok":false,"reason":"다른 거래를 처리 중입니다. 잠시 뒤 다시 시도하세요"}
	busy = true
	if arriving:
		# The stack owner's seal: whole receipts change sides in this save.
		STACK.busy = true
		STACK._candidate_kind = "warehouse_transfer"
		STACK._candidate = staged.duplicate(true)
	var error: Error = world.quest_item_provider.commit_held_save(world,staged) if staged.has("quest_state") else world._save_game(true,staged)
	if arriving:
		STACK._candidate = {}
		STACK._candidate_kind = ""
		STACK.busy = false
	if error == OK:
		if staged.has("quest_state"): world.quest_service.item_grants = staged.quest_state.item_grants
		world.inventory = staged.inventory
		world.item_instances = staged.item_instances
		world.warehouse.restore(staged.warehouse)
		world.gold = int(staged.gold)
		if staged.has("consumable_state"): world.consumable_service.import_state(staged.consumable_state)
		state = staged[KEY]
	busy = false
	if error != OK: return {"ok":false,"reason":STACK.refused_save(world,"저장 결과를 확인할 수 없습니다 · 다시 접속한 뒤 이용하세요") if native else "저장 실패 · 아이템·아데나·창고 보존"}
	var cart: Array = plan.cart.duplicate(true)
	var problem: String = _move_parts(plan.get("splits",[]),cart)
	if arriving or not plan.get("splits",[]).is_empty(): STACK.fold_warehouse(world)
	world.publish_bag_change_hud("inventory_automation.commit_plan")
	world.hud.refresh_inventory(world.inventory)
	world.hud.append_log("자동 정비 · %d항목 · +%d 아데나" % [cart.size(),int(plan.payment)])
	world.hud.show_message("자동 처리 완료 · %d항목%s" % [cart.size()," · "+problem if not problem.is_empty() else ""])
	return {"ok":true,"cart":cart,"payment":plan.payment}

## Splits and stores the rest of a deposit through the stack owner. What it
## refuses stays in the bag and leaves the cart.
func _move_parts(parts: Array, cart: Array) -> String:
	var problem: String = ""
	for part: Dictionary in parts:
		var moved: Dictionary = STACK.transfer_warehouse(world,part.name,int(part.quantity),"deposit",part.id)
		if moved.get("ok",false): continue
		problem = str(moved.get("message",moved.get("reason","일부를 맡기지 못했습니다")))
		for row: Dictionary in cart:
			if row.mode == "deposit" and row.name == part.name: row.quantity = int(row.quantity) - int(part.quantity)
	for index: int in range(cart.size()-1,-1,-1):
		if int(cart[index].quantity) < 1: cart.remove_at(index)
	return problem
