extends RefCounted
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Shared exact-ID supplier contract. Prices/recipes/skills remain with owners.
const SUPPLY=preload("res://scripts/cards/native_awakening_supply.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const KEPT = preload("res://scripts/shop/cash_box_removed523.gd")
const WATERS = preload("res://scripts/loot/counted_waters523.gd")
const MAX_EXACT_JSON_INTEGER: int = 9007199254740991
## Original craft materials once supplied under a name-only Inven shop key.
## These also have a registered 523 material stack and original cash rewards.
const SHARED_SHOP_MATERIAL_IDS: Array[int] = [6241, 129274, 216053]

## User decision 2026-11-13: original reward rows of the crafting coins and the
## honor coin add to the existing coin wallets (inventory key = wallet name),
## the same wallets the expedition bridge already credits. The original row
## must still be this exact non-test Currency row of that wallet.
## 2026-12-10: 147672 ([화폐] 수호석) pays the 수호석 wallet the guardian
## costs read: original CurrencyUnitClass 832 binds Currency 822 to ItemClass
## 147672 (data/growth/guardian_source523.json); ItemCraft 71112 makes it.
const COIN_WALLETS={3242:"변신 제작 코인",3252:"마법인형 제작 코인",3631:"명예 코인",246058:"성물 제작 코인",147672:"수호석"}
static func coin_wallet(id: int) -> String:
	if not COIN_WALLETS.has(id):return ""
	var raw: Dictionary=preload("res://scripts/resources/current523_definition_rows.gd").row("ItemClass",id)
	if raw.get("TestItem")!=false or int(raw.get("CategoryID",0))!=122 or int(raw.get("GradeID",0))!=1:return ""
	var bridge: Script=load("res://scripts/expedition/reward_bridge.gd")
	var label: String=preload("res://scripts/loot/currency_drops.gd").canonical_name(str(bridge.call("untagged",str(raw.get("Name","")))))
	return str(COIN_WALLETS[id]) if label==COIN_WALLETS[id] else ""

## `shared_entries`: the caller never edits a staged physical entry in place
## (it only adds or replaces entries). The staged table is then a new
## dictionary sharing the existing entries with `world` instead of a deep copy
## of the whole bag; this supplier itself only adds entries.
static func stage(world: Node, grants: Array, origin: Dictionary, shared_entries: bool = false) -> Dictionary:
	return _prepare(world, kept_grants(grants), origin, true, shared_entries)

## Check one possible box outcome against live balances. Each outcome is
## checked independently and only the drawn rewards create physical items.
static func quote_grant(world: Node, grant: Dictionary) -> Dictionary:
	return _prepare(world, kept_grants([grant]), {}, false)

## User decision 2026-12-08 ("다이아는 유지"): a new grant of a TestItem
## 드래곤의 (고급) 다이아몬드 (각인) gives the kept 523 item in the grant's own
## amount, bless and enchant (cash_box_removed523.KEPT_SUBSTITUTES, the pairs the
## cash boxes already give). Applied here, at the grant call only: definitions,
## records and the bakes built from them keep the original ids.
static func kept_id(item_class_id: int) -> int:
	return int(KEPT.KEPT_SUBSTITUTES.get(item_class_id, item_class_id))

static func kept_grants(grants: Array) -> Array:
	var result: Array = grants
	for index: int in grants.size():
		var grant: Variant = grants[index]
		if not grant is Dictionary: continue
		var raw: Variant = grant.get("item_class_id")
		if typeof(raw) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(raw)) or float(raw) != floorf(float(raw)): continue
		var substitute: int = int(KEPT.KEPT_SUBSTITUTES.get(int(raw), 0))
		if substitute <= 0: continue
		if is_same(result, grants): result = grants.duplicate()
		var mapped: Dictionary = (grant as Dictionary).duplicate()
		mapped["item_class_id"] = float(substitute) if typeof(raw) == TYPE_FLOAT else substitute
		result[index] = mapped
	return result

## The existing owner used by both mapped delivery and a shop's offer preview.
static func period_record(world: Object, id: int, bless: int = 1) -> Dictionary:
	var canonical_id: int = PERIOD.canonical(id)
	if not PERIOD.TARGETS.has(canonical_id) or RETIRED_ITEMS.item(id) or RETIRED_ITEMS.item(canonical_id):return {}
	var definition: Dictionary = D.definition_id(str(canonical_id))
	var base: Dictionary = definition.get("native_record",{})
	var registered: Dictionary = world._catalog_item_from_source_id("m523:item:"+str(canonical_id))
	if base.is_empty() or registered.is_empty():return {}
	if registered.get("type") == "문양 재료" and world.has_method("source_symbol_reward_record"):
		return world.source_symbol_reward_record(canonical_id,registered,definition.original_item) if bless==1 else {}
	if not D.matches(registered,base):return {}
	return D.variant_item(base,bless)

static func _prepare(world: Node, grants: Array, origin: Dictionary, issue: bool, shared_entries: bool = false) -> Dictionary:
	if grants.is_empty() or (issue and origin.is_empty()): return {"ok":false,"error":"원본 지급 출처·명세 필요"}
	var inventory: Dictionary = world.inventory.duplicate(true) if issue else world.inventory
	var instances: Dictionary = world.item_instances.duplicate(not shared_entries) if issue else {}
	var gold: int = world.gold
	var acquired_classes: Dictionary = {}
	for grant: Dictionary in grants:
		for field: String in ["item_class_id","amount","bless_raw","enchant"]:
			var value: Variant = grant.get(field)
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > MAX_EXACT_JSON_INTEGER: return {"ok":false,"error":"원본 지급 수치 형식 확인 실패"}
		var requested_id: int = PERIOD.held_id(grant.item_class_id)
		if requested_id <= 0:return {"ok":false,"error":"정상 원본 아이템 ID 확인 실패"}
		var canonical_id: int = PERIOD.canonical(requested_id)
		var id: String = str(canonical_id)
		if RETIRED_ITEMS.item(requested_id) or RETIRED_ITEMS.item(canonical_id):return {"ok":false,"error":RETIRED_ITEMS.REASON}
		var dummy: Script=preload("res://scripts/quests/source_dummy523.gd")
		if not dummy.item_id_evidence(requested_id).is_empty() or (canonical_id!=requested_id and not dummy.item_id_evidence(canonical_id).is_empty()):return {"ok":false,"error":"원본 더미 선언 아이템은 신규 지급에서 제외 · 기존 소유 보존"}
		var coin: String=coin_wallet(int(id))
		if not coin.is_empty():
			if float(grant.get("item_class_id",-1))!=int(id) or float(grant.get("amount",0))!=floorf(float(grant.get("amount",0))) or int(grant.get("amount",0))<1 or float(grant.get("bless_raw",0))!=1 or float(grant.get("enchant",-1))!=0:return {"ok":false,"error":"원본 코인 지급 수량·일반 축복·강화 조건 불일치"}
			var coin_amount: int=int(grant.amount);var coin_before: Variant=inventory.get(coin,0)
			if not D._source_integer(coin_before) or int(coin_before)<0 or int(coin_before)>MAX_EXACT_JSON_INTEGER-coin_amount:return {"ok":false,"error":"원본 코인 지급 후 수량 정수 범위 초과 · 기존 보유 보존"}
			if issue: inventory[coin]=int(coin_before)+coin_amount
			continue
		if int(id) in SUPPLY.IDS:
			var amount_value: Variant=grant.get("amount",0)
			if float(grant.get("item_class_id",-1))!=int(id) or float(amount_value)!=floorf(float(amount_value)) or int(amount_value)<1 or grant.get("bless_raw")!=1 or grant.get("enchant")!=0:return {"ok":false,"error":"새 원문 각성 공급 수량·일반 축복·강화 조건 불일치"}
			var current: Dictionary=SUPPLY.record(int(id))
			if current.is_empty() or not SUPPLY.exact(world._catalog_item_from_source_id(str(current.sourceId)),int(id)):return {"ok":false,"error":"새 원문 각성 공급 정의 미등록 · 기존 소유 보존"}
			var name_value: String=SUPPLY.key(current);var previous_amount: Variant=inventory.get(name_value,0)
			if not SUPPLY.integer(previous_amount) or int(previous_amount)>MAX_EXACT_JSON_INTEGER-int(amount_value):return {"ok":false,"error":"원문 공급 수량 범위 초과"}
			if not issue: continue
			var typed: Dictionary=SUPPLY.stage_grant(current,int(amount_value),instances,origin)
			if not typed.get("ok",false):return {"ok":false,"error":"새 원문 각성 공급 영수증 생성 실패"}
			instances=typed.item_instances;inventory[name_value]=int(previous_amount)+int(amount_value)
			(acquired_classes.get_or_add(name_value,{}) as Dictionary)[canonical_id] = true
			continue
		var summary: Dictionary = D.definition_id(id)
		if summary.is_empty() or summary.get("original_item",{}).get("TestItem",true): return {"ok":false,"error":"정상 원본 아이템 ID 확인 실패"}
		var amount: int = int(grant.get("amount",0))
		var bless: int = int(grant.get("bless_raw",0))
		var enchant: int = int(grant.get("enchant",-1))
		if amount <= 0 or amount > 9007199254740991 or bless not in [1,2,3] or enchant < 0 or float(grant.get("amount",0)) != amount or float(grant.get("bless_raw",0)) != bless or float(grant.get("enchant",-1)) != enchant: return {"ok":false,"error":"원본 지급 수량·축복·강화 명세 확인 실패"}
		var base: Dictionary = summary.get("native_record",{})
		var record: Dictionary = D.variant_item(base,bless)
		if record.is_empty():return {"ok":false,"error":"새 원문 아이템 DTO 참조 미해결 · 기존 소유 보존"}
		var catalog_row: Dictionary = world._catalog_item_from_source_id(str(record.sourceId))
		# A blessed/cursed non-equipment stack (" · 축복"/" · 저주") is no catalog
		# row: it is the variant of its registered base row (bless_stack_record).
		if catalog_row.is_empty() and bless != 1 and not D.equipment(record):
			var base_row: Dictionary = world._catalog_item_from_source_id(str(base.sourceId))
			if D.matches(base_row, base): catalog_row = D.variant_item(base_row, bless)
		if catalog_row.get("type") == "문양 재료" and world.has_method("source_symbol_reward_record"):
			if bless != 1 or enchant != 0: return {"ok":false,"error":"원본 문양 재료의 축복·강화 상태 확인 필요"}
			var material: Dictionary = world.source_symbol_reward_record(int(id), catalog_row, summary.original_item)
			if material.is_empty(): return {"ok":false,"error":"문양 재료 원본 등록·사용 조건 확인 필요"}
			var key: String = str(material.name)
			var previous: Variant = inventory.get(key, 0)
			var limit: int = int(summary.original_item.get("MaxStackAmount", 0))
			if not D._source_integer(previous) or int(previous) < 0 or amount > mini(10000, limit) or int(previous) > MAX_EXACT_JSON_INTEGER - amount:
				return {"ok":false,"error":"문양 재료 지급 수량 범위 초과"}
			if not issue: continue
			# The symbol service consumes one explicitly selected physical ID.
			# Reward UIDs use the supplier's existing UUID convention, keeping the
			# floor owner's sequential ID allocator independent of a staged reward.
			# A blessing water is a count, except where its name has entries.
			for unit: int in (amount if WATERS.needs_entry(material,instances) else 0):
				var uid: String = Crypto.new().generate_random_bytes(16).hex_encode()
				while instances.has(uid): uid = Crypto.new().generate_random_bytes(16).hex_encode()
				instances[uid] = {"name":key, "level":0, "record":material.duplicate()}
			inventory[key] = int(previous) + amount
			(acquired_classes.get_or_add(key,{}) as Dictionary)[canonical_id] = true
			continue
		if not D.matches(catalog_row,record): return {"ok":false,"error":"원본 공급 카탈로그 미등록"}
		if enchant > 0 and not D.equipment(record): return {"ok":false,"error":"비장비 원본 강화값 미지원"}
		var wallet: String = D.currency_identity_name(record)
		var stock: Script=load("res://scripts/loot/current523_native_stack.gd")
		var stack_supported: bool=not stock.call("supply_profile",record).is_empty()
		if not D.equipment(record) and wallet!="아데나" and not stack_supported:return {"ok":false,"error":"새 원문 비장비 물리 수량·소비 소유자 연결 대기 · 입력과 보상 보존"}
		var key: String = wallet if not wallet.is_empty() else str(record.name)
		if wallet == "아데나":
			if gold < 0 or gold > MAX_EXACT_JSON_INTEGER-amount: return {"ok":false,"error":"원본 지급 후 재화 정수 범위 초과 · 기존 보유 보존"}
			gold += amount
		else:
			var previous_value: Variant=inventory.get(key,0)
			if not D._source_integer(previous_value):return {"ok":false,"error":"기존 소지 수량 정수 형식 보존"}
			var previous: int=int(previous_value)
			if previous < 0 or previous > MAX_EXACT_JSON_INTEGER-amount: return {"ok":false,"error":"원본 지급 후 수량 정수 범위 초과 · 기존 보유 보존"}
			if issue: inventory[key] = previous+amount
		var equipment: bool = D.equipment(record)
		if equipment and amount > 65536: return {"ok":false,"error":"물리 장비 묶음 지급 크기 초과"}
		if not issue: continue
		if wallet.is_empty():
			(acquired_classes.get_or_add(key,{}) as Dictionary)[canonical_id] = true
		var supplier: Dictionary = origin
		if canonical_id != requested_id:
			supplier = origin.duplicate(false)
			supplier["period_source_item_class_id"]=requested_id
		if stack_supported:
			# The working inventory already owns a detached copy of its rows.
			# Each reward adds a new physical ID to that copy.
			var staged: Dictionary=stock.call("stage_grant",record,amount,instances,supplier,true)
			if not staged.get("ok",false):return {"ok":false,"error":"원본 물리 공급 영수증 생성 실패"}
			instances=staged.item_instances
		if equipment:
			var state: String = {1:"normal",2:"blessed",3:"cursed"}[bless]
			record["bless_state"] = state
			for index: int in range(amount):
				var uid: String = Crypto.new().generate_random_bytes(16).hex_encode()
				while instances.has(uid): uid = Crypto.new().generate_random_bytes(16).hex_encode()
				instances[uid] = {"name":str(record.name),"record":NATIVE_FIELDS.full(record).duplicate(true),"level":enchant,"element":"","element_level":0,"bless_state":state,"source_m_reward_proof":{"source_snapshot":"patch523","item_class_id":int(id),"source_item_class_id":int(id),"bless":bless,"enchant":enchant,"supplier":origin.duplicate(true)}}
	if not issue: return {"ok":true}
	return {"ok":true,"overrides":{"inventory":inventory,"item_instances":instances,"gold":gold},"acquired_classes":acquired_classes}

static func commit(world: Node, grants: Array, origin: Dictionary) -> bool:
	var result: Dictionary = stage(world,grants,origin)
	if not result.get("ok",false): world.hud.show_message(str(result.error));return false
	if world._save_game(true,result.overrides) != OK: world.hud.show_message("원본 지급 저장 실패 · 기존 보유 보존");return false
	world.inventory = result.overrides.inventory
	world.item_instances = result.overrides.item_instances
	world.gold = int(result.overrides.gold)
	note_committed_acquisitions(world,result.get("acquired_classes",{}))
	world.hud.refresh_inventory(world.inventory)
	world._update_hud("patch523_item_inventory.commit")
	return true

## A stage only proposes ownership changes. Publishers call this once the
## same transaction has accepted the bag balances and exact item records.
static func note_committed_acquisitions(world: Node, acquired_classes: Dictionary) -> void:
	if acquired_classes.is_empty(): return
	var hud: Variant = world.get("hud")
	if not is_instance_valid(hud) or not hud.has_method("note_bag_acquisition"): return
	for name: String in acquired_classes:
		for item_class: int in acquired_classes[name]:
			hud.note_bag_acquisition(name,item_class)
