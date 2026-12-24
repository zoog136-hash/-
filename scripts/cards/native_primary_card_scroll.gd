extends RefCounted
## Reviewed finite-use 523 scrolls for the primary card slots. The secondary
## slot has its own infinite-use scrolls and stays with its existing owner.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const ITEMS := {421: ["변신", 1], 844: ["마법인형", 2], 245768: ["성물", 98]}
const DURATION := 1800
const EXPIRES := "source_primary_scroll_expires_utc"
## sourceId of the card worn before the scroll, worn again when it ends.
const PREVIOUS := "source_primary_scroll_previous"

static var _generation := -1
static var _specs: Dictionary = {}


static func spec(id: int) -> Dictionary:
	if not ITEMS.has(id): return {}
	var generation := SOURCE.cache_generation()
	if generation != _generation:
		_generation = generation
		_specs.clear()
	if not _specs.has(id): _specs[id] = _read_spec(id)
	return _specs[id]


static func _read_spec(id: int) -> Dictionary:
	var item: Dictionary = SOURCE.row("ItemClass", id)
	var deck: int = ITEMS[id][1]
	if item.get("TestItem") != false or item.get("CategoryID") != 4 or item.get("TargettingTypeID") != 1 \
			or item.get("ServiceRegionCode") != "" or item.get("CanUseWhenInvisible") != true \
			or not SOURCE.declared_exclusion("ItemClass", item).is_empty() \
			or SOURCE.row("BuffCardDeck", deck).is_empty(): return {}
	var expected: Dictionary = {
		"BuffDeckID": ["BuffDeckID", deck], "BuffDuration": ["Seconds", DURATION],
		"PresetConsumeItem": ["TrueFalse", 1], "AutoBuffOverlapDuration": ["MilliSeconds", 5000],
	}
	if deck == 1:
		expected["ConsumeTerritoryClassID"] = ["ConsumeTerritoryClassID", 10261]
		expected["ItemConsumeEffectSpriteID"] = ["SpriteID", 6082]
	else:
		expected["BuffCardSummonSlotIndex"] = ["BuffCardSummonSlotType", 1]
	var links: Array[Dictionary] = SOURCE.related("ItemBonus", "ItemClassID", id)
	if links.size() != expected.size(): return {}
	var seen: Dictionary = {}
	for link: Dictionary in links:
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		var kind: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		var label: String = str(kind.get("Name", ""))
		var unit: Variant = SOURCE.row("Unit", int(kind.get("UnitID", 0))).get("Name")
		if not expected.has(label) or seen.has(label) or link.get("IsPossession") != false \
				or bonus.get("BonusApplicationTypeID") != 0 or bonus.get("BonusApplicationTargetID") != 0: return {}
		if unit != expected[label][0] or bonus.get("Value") != expected[label][1]: return {}
		seen[label] = true
	return {"category": ITEMS[id][0], "deck": deck, "seconds": DURATION,
		"territory_class_ids": [10261] if deck == 1 else [], "sprite_id": 6082 if deck == 1 else 0}


static func prepare(world: Node, selection: Dictionary) -> Dictionary:
	var id: int = int(selection.item_class_id)
	var rule: Dictionary = spec(id)
	if rule.is_empty(): return _fail("원본 소환 주문서 정의 확인 필요")
	var relic: bool = rule.deck == 98
	if (relic and not world._patch523_item_allowed()) or world.hp <= 0 or world._option_awakening_busy() \
			or world.death_recovery.blocked() or world.save_path() != selection.save_path:
		return _fail("현재 소환 주문서를 사용할 수 없습니다")
	var key: String = selection.name
	var uid: String = selection.uid
	var stack: Script = load("res://scripts/loot/current523_native_stack.gd")
	var owned: Dictionary = stack.proof(world, uid) if not uid.is_empty() else {}
	var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
	if record.get("name") != key or record.get("source_item_class_id") != id or record.get("source_bless_raw") != 1 \
			or world._item_locked(key) or world._item_locked(key, uid):
		return _fail("선택한 원본 주문서의 소지·잠금 상태를 확인하세요")
	if uid.is_empty():
		if world.catalog_item_variant_count.get(key, 0) != 1 or stack.plain_balance_remaining(world, key) <= 0:
			return _fail("선택한 원본 주문서의 보유 수량을 확인하세요")
	elif owned.is_empty() or owned.record.get("name") != key or owned.record.get("sourceId") != record.get("sourceId") \
			or (selection.has("receipt") and selection.receipt != owned.receipt):
		return _fail("선택한 원본 주문서의 소지 증명을 확인하세요")
	var issue: String = USE.eligibility(world, record) if relic else DROPS.deadline_problem(record, int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
	if not issue.is_empty(): return _fail(issue)
	return {"ok": true, "rule": rule, "owned": owned}


## Recheck the selected stock at confirm time. An older exact inventory key
## can coexist with physical stacks and spends only its unreceipted remainder.
static func stage_payment(world: Node, selection: Dictionary) -> Dictionary:
	var ready: Dictionary = prepare(world, selection)
	if not ready.get("ok", false): return ready
	var owned: Dictionary = ready.owned
	if not owned.is_empty():
		var stack: Script = load("res://scripts/loot/current523_native_stack.gd")
		return stack.stage_debit(world, [{"physical_id": selection.uid, "quantity": 1,
			"expected_quantity": owned.remaining, "expected_remaining": int(owned.remaining) - 1,
			"source_native_stack_receipt": owned.receipt}])
	var key: String = selection.name
	var bag: Dictionary = world.inventory.duplicate()
	if int(bag[key]) == 1: bag.erase(key)
	else: bag[key] = int(bag[key]) - 1
	return {"ok": true, "overrides": {"inventory": bag}}


## The card worn before the scroll, or {}: none was worn, or it can no longer be
## worn (not owned any more, or away on an expedition).
static func previous_card(world: Node, category: String, card: Dictionary) -> Dictionary:
	var identity: String = str(card.get(PREVIOUS, ""))
	if identity.is_empty(): return {}
	for record: Dictionary in world.catalog_db.get(category, []):
		if str(record.get("sourceId", "")) != identity: continue
		var current: Dictionary = world.BASE508.canonical(record) if world.BASE508.native(record) else record
		if current.is_empty() or world.expedition_local.reserved(world.CARD_DRAW_FUSION.card_id(current)): return {}
		if current.get("source_snapshot", "") == "patch523" and not world._patch523_card_available(category, current): return {}
		return current.duplicate(true)
	return {}


## What a scroll read now returns to: the worn card, or the one waiting behind
## a scroll card that is still running.
static func previous_identity(worn: Dictionary) -> String:
	return str(worn.get(PREVIOUS, "")) if worn.has(EXPIRES) else str(worn.get("sourceId", ""))


static func expired_categories(equipped: Dictionary, now: int) -> Array[String]:
	var result: Array[String] = []
	for entry: Array in ITEMS.values():
		var category: String = entry[0]
		var card: Variant = equipped.get(category, {})
		if not card is Dictionary or not card.has(EXPIRES): continue
		var deadline: Variant = card[EXPIRES]
		if not (deadline is int or deadline is float) or not is_finite(float(deadline)) \
				or float(deadline) != floorf(float(deadline)) or float(deadline) > 9007199254740991.0 \
				or float(deadline) <= float(now):
			result.append(category)
	return result


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message + " · 주문서 보존"}
