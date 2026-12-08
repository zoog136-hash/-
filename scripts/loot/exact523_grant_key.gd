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
