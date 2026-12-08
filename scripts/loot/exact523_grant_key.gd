extends RefCounted
## New grants of an item that IS a registered 523 ItemClass go under its exact
## 523 key "<name> · 원본#<id>" with the shared supplier's receipt
## (patch523_item_inventory.stage), never under a bare name key.
##
## User report 2026-12-08 (OTA 523.1319, real save): the same item was held
## under two bag keys, e.g. "마법서 (라이트)(각인)" and
## "마법서 (라이트)(각인) · 원본#177192". Saves that already hold such keys are
## moved on load (legacy_item_migration523, #1343); this stops new ones at the
## grant paths that still issued a TWILIGHT name record of a 523 item: the
## skill-book merchant's bridge book (twilight-shop523-book), catalog twins
## and TWILIGHT stand-ins named like a 523 item (shop ITEM_BINDINGS).
##
## "The same item" is the load migration's own reading
## (legacy_item_migration523.native_twin_id), so a new grant lands on the key
## the migration would move an old one to. A stand-in sold or boxed as an
## exact ItemClass (`hint`) is that ItemClass when its 523 name is the same.
## The registered 523 record must be a non-test, non-equipment native item of
## exactly that name with a physical stack owner (supply_profile).
## Shop consumables, 회복제, owned draw tickets and the cash-package
## 빛나는 장비 보호 주문서 are redirected too (user decision 2026-12-08:
## no item under two keys; legacy_item_migration523.shop_consumable_id): each
## is used through its 523 key's own owner.
## Never redirected: equipment (physical instance rules), wallets/coins and
## system keys, period items, cash package boxes and other TWILIGHT-only
## cash items, held quest rewards ("[원본 보상] …") and the items that already
## have a dedicated shared-stack route (상급 축복의 가루, shop materials).
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const LEGACY = preload("res://scripts/loot/legacy_item_migration523.gd")
const SUFFIX: String = " · 원본#"
const ADVANCED_POWDER_ID: int = 117544

## The ItemClass a bare-name grant of `name_value` (catalog `record`; read from
## the catalog when empty) is, or 0 when it keeps its own key. `hint` > 0 is
## the exact ItemClass the caller is granting: any other reading returns 0.
static func item_class_id(world: Node, name_value: String, record: Dictionary = {}, hint: int = 0) -> int:
	if world == null or not world.has_method("_catalog_item_from_source_id") or not world.has_method("_find_catalog_item_record"): return 0
	if name_value.is_empty() or name_value.contains(SUFFIX) or name_value.begins_with("[원본") or name_value.begins_with("TWILIGHT · ") or name_value.contains("(기간)"): return 0
	if record.is_empty(): record = world._find_catalog_item_record(name_value)
	if record.get("source_m_native_item", false): return 0
	# The migration's own answer (its twin map also covers TWILIGHT local
	# crafting rows such as 유일 제작 비법서 that are flagged drop_as_equipment;
	# the 523 item itself must be non-equipment, checked below).
	var id: int = LEGACY.native_twin_id(world, name_value)
	# A source-less stand-in granted as an exact ItemClass (e.g. the shop sells
	# #549 under the stand-in "드래곤의 다이아몬드") is that ItemClass.
	var stand_in: bool = not record.is_empty() and not D.equipment(record) and str(record.get("source", "")).is_empty() and str(record.get("source_snapshot", "")).is_empty() and str(record.get("sourceId", "")).is_empty() and str(record.get("slot", "")) in ["consumable", "material"]
	if hint > 0 and id != hint and stand_in: id = hint
	if id <= 0 or (hint > 0 and id != hint): return 0
	if id == ADVANCED_POWDER_ID or id in INVENTORY.SHARED_SHOP_MATERIAL_IDS or not INVENTORY.coin_wallet(id).is_empty(): return 0
	var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
	if native.get("source_m_native_item") != true or native.get("source_test_item", false) == true or D.equipment(native): return 0
	var native_name: String = str(native.get("name", ""))
	var at: int = native_name.rfind(SUFFIX)
	if at < 0 or native_name.substr(at + SUFFIX.length()) != str(id): return 0
	if LEGACY.normalize(native_name.substr(0, at)) != LEGACY.normalize(name_value): return 0
	if STACK.supply_profile(native).is_empty(): return 0
	return id

## General craft results (제작 window, world._patch523_craft_requested; user
## decision 2026-12-08 "안 겹치는 아이템이 없게"). A recipe whose result row
## names a 523 ItemClass by its bare catalog name (patch523:258482 ->
## "[마법인형 카드] 네메시스", #370562) used to add the result under that bare
## key. The result goes to the item's 523 key instead, with the supplier's
## receipt: the awakening supplier's typed key and receipt for its items
## (legacy_item_migration523.supply_twin_id), the registered m523 stack for
## any other bare 523 item (item_class_id). Equipment (physical instances),
## wallets/coins, symbol materials kept by their own owner under the bare key,
## period items and outputs that already name a 523 key are unchanged.
##
## `before` is the live bag before the craft, `transaction` the staged craft
## (patch523_rules.execute after the native-stack join), `output` the
## selected output or one bonus output. Returns the transaction (moved) or
## {"ok":false, "reason"}; "craft_523_key" records each move.
static func craft_output(world: Node, before: Dictionary, transaction: Dictionary, output: Dictionary, origin: Dictionary) -> Dictionary:
	if not transaction.get("ok", false) or output.is_empty() or output.get("physical", false) or output.get("wallet_currency", false) or output.get("empty_result", false): return transaction
	if output.has("inventory_key") or int(output.get("bless_code", 1)) != 1 or int(output.get("level", 0)) != 0: return transaction
	var bare: String = str(output.get("item", ""))
	var source_id: String = str(output.get("source_id", ""))
	if bare.is_empty() or bare.contains(SUFFIX) or not source_id.is_valid_int() or int(source_id) <= 0: return transaction
	var hint: int = int(source_id)
	var record: Dictionary = world._find_catalog_item_record(bare)
	var target: Dictionary = {}
	var supplier: bool = LEGACY.supply_twin_id(world, bare, record, hint) == hint
	if supplier: target = INVENTORY.SUPPLY.record(hint)
	elif item_class_id(world, bare, record, hint) == hint: target = world._catalog_item_from_source_id("m523:item:%d" % hint)
	if target.is_empty(): return transaction
	var key: String = INVENTORY.SUPPLY.key(target) if supplier else str(target.get("name", ""))
	if key.is_empty() or key == bare: return transaction
	# Only the units this craft added under the bare key move; a stack the bag
	# already held there is the load migration's (legacy_item_migration523).
	var staged: Dictionary = transaction.inventory
	var added: int = int(staged.get(bare, 0)) - int(before.get(bare, 0))
	if added <= 0: return transaction
	for uid: Variant in transaction.item_instances:
		var entry: Variant = transaction.item_instances[uid]
		if entry is Dictionary and str(entry.get("name", "")) == bare and not world.item_instances.has(uid):
			return {"ok":false, "reason":"제작 결과의 원본 키 이동 전 새 개체 확인 필요 · 재료 보존"}
	var granted: Dictionary = INVENTORY.SUPPLY.stage_grant(target, added, transaction.item_instances, origin, true) if supplier else STACK.stage_grant(target, added, transaction.item_instances, origin, true)
	if not granted.get("ok", false): return {"ok":false, "reason":"제작 결과의 원본 키 지급 영수증 생성 실패 · 재료 보존"}
	var previous: Variant = staged.get(key, 0)
	if typeof(previous) not in [TYPE_INT, TYPE_FLOAT] or int(previous) < 0 or int(previous) > 9007199254740991 - added: return {"ok":false, "reason":"제작 결과의 원본 키 수량 범위 초과 · 재료 보존"}
	if int(staged.get(bare, 0)) == added: staged.erase(bare)
	else: staged[bare] = int(staged[bare]) - added
	staged[key] = int(previous) + added
	transaction.item_instances = granted.item_instances
	var receipt_id: String = str(transaction.get("source_craft_receipt_id", ""))
	if not receipt_id.is_empty() and transaction.get("consumable_state", {}).get("source_quest_craft_receipts", {}).has(receipt_id): transaction.consumable_state.source_quest_craft_receipts[receipt_id].output_physical_ids.append(str(granted.id))
	var moves: Array = transaction.get("craft_523_key", [])
	moves.append({"from":bare, "to":key, "item_class_id":hint, "quantity":added, "owner":"awakening_supply" if supplier else "native_stack", "physical_id":str(granted.get("id", ""))})
	transaction["craft_523_key"] = moves
	return transaction
