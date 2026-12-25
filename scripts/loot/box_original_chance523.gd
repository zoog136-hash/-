extends RefCounted
## The original chance of a lucky bag's random reward (user decision
## 2026-12-24). LuckyBagEntityView.Probability is out of 10,000,000; when the
## rows of a box add up to less, the rest gives no random reward (역사서 1장
## 주머니 #113032: 222,222 = 2.22222%). The projected spec instead draws over
## the box's own total ("approx_renormalized"), which gave it every time.
##
## A box whose rows of 드래곤의 (고급) 다이아몬드 (각인) #113892/#113902 were
## left out as test items (월드 보스 상자 #111254 and its kind) gets them back
## at their original chance as the kept items (cash_box_removed523
## KEPT_SUBSTITUTES); 올드 보스 주머니 #137633 gets its 5% of #111244 back as #549.
## Every other left-out test row (루비, 사파이어, 시간 충전석, 뽑기권) keeps its
## share and gives nothing, so 명예 코인 falls at its own 10%.
##
## Runtime reader of the projected spec: the projection and the stack owner are
## bake producer inputs and stay as they are. A box with a full total keeps the projected spec and draw.
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const KEPT = preload("res://scripts/shop/cash_box_removed523.gd")
const WHOLE: int = 10000000
## The kept diamonds, with the one only #137633 holds.
static var DIAMONDS: Dictionary = KEPT.KEPT_SUBSTITUTES.merged({111244:549})
const NOTHING: String = "상자를 열었지만 아무것도 나오지 않았습니다"
## Left-out rows by LuckyBagClass ID, read once per original archive.
static var _left_out: Dictionary = {}
static var _identity: String = ""

static func _left_out_rows(bag_id: int, dropped: Array) -> Array:
	var identity: String = str(SOURCE.identity().get("source_sha256", ""))
	if _identity != identity:
		_left_out.clear()
		_identity = identity
	if _left_out.has(bag_id): return _left_out[bag_id]
	var ids: Dictionary = {}
	for id: Variant in dropped: ids[int(id)] = true
	var rows: Array = []
	for row: Dictionary in SOURCE.related("LuckyBagEntityView", "LuckyBagClassID", bag_id):
		var id: int = int(row.get("ItemClassID", 0))
		if not ids.has(id): continue
		var classes: Array = []
		for limit: Dictionary in SOURCE.related("LuckyBagEntityClassLimit", "LuckyBagEntityID", int(row.ID)): classes.append(int(limit.ClassID))
		var kind: int = int(row.get("LuckyBagEntityTypeID", 0))
		rows.append({"source_entity_id":row.ID, "item_class_id":float(DIAMONDS.get(id, id)), "amount":row.ItemAmount, "bless_raw":row.ItemBlessCodeID, "enchant":row.ItemEnchant,
			"class_ids":classes, "entity_type_id":kind, "entity_type":"IsGiven" if kind == 1 else "Probability", "probability_raw":row.Probability,
			"approx_substituted_from":row.ItemClassID, "kept":DIAMONDS.has(id)})
	_left_out[bag_id] = rows
	return rows

## `original` itself for a box whose draw does not change, else its copy with
## the kept diamond rows and "unfilled_gives_nothing".
static func spec(original: Dictionary) -> Dictionary:
	if not original.get("approx_renormalized", false) or original.has("approx_class_pool") or int(original.get("source_probability_denominator", 0)) != WHOLE: return original
	var left: Array = _left_out_rows(int(original.get("lucky_bag_class_id", 0)), original.approx_dropped_test_rewards) if original.has("approx_dropped_test_rewards") else []
	var kept: Array = left.filter(func(row: Dictionary) -> bool: return row.kept)
	var partial: bool = false
	var totals: Dictionary = original.get("class_probability_totals", {}).duplicate()
	for key: String in totals:
		for row: Dictionary in kept:
			if int(row.entity_type_id) == 0 and USE.class_matches(row.class_ids, int(key)): totals[key] = int(totals[key]) + int(row.probability_raw)
		partial = partial or int(totals[key]) < WHOLE
	if not partial and kept.is_empty(): return original
	var result: Dictionary = original.duplicate(false)
	result.erase("approx_renormalized")
	result["unfilled_gives_nothing"] = true
	result["class_probability_totals"] = totals
	if not kept.is_empty():
		var rewards: Array = original.rewards.duplicate()
		for row: Dictionary in kept:
			var reward: Dictionary = row.duplicate()
			reward.erase("kept")
			rewards.append(reward)
		rewards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.source_entity_id) < int(b.source_entity_id))
		result["rewards"] = rewards
	return result

## What the item text (patch523_monster_drops item_details, which lists the
## projected rows) leaves out: the kept diamonds and the part without a reward.
static func text(record: Dictionary) -> String:
	var original: Variant = FIELDS.field_view(DROPS.item_definition(record).get("native_record", {}), "source_use_spec", {})
	if not original is Dictionary or not original.get("approx_renormalized", false): return ""
	var box: Dictionary = spec(original)
	if is_same(box, original): return ""
	var lines: PackedStringArray = []
	for reward: Dictionary in box.rewards:
		if DIAMONDS.has(int(reward.get("approx_substituted_from", 0))):
			lines.append("%s ×%d · %.6f%%" % [DROPS._reward_name(int(reward.item_class_id)), int(reward.amount), float(reward.probability_raw) * 100.0 / WHOLE])
	var totals: Array = box.class_probability_totals.values()
	if not totals.is_empty() and totals.min() == totals.max() and int(totals[0]) < WHOLE: lines.append("나머지 %.6f%%는 확률 보상 없음" % ((WHOLE - int(totals[0])) * 100.0 / WHOLE))
	return "" if lines.is_empty() else "\n" + "\n".join(lines)

## One opening, as USE.select_rewards; an empty "rewards" is a box that gave nothing.
static func draw(box: Dictionary, class_id: int, rng: RandomNumberGenerator, draws: int = 1) -> Dictionary:
	if not box.get("unfilled_gives_nothing", false): return USE.select_rewards(box, class_id, rng, draws)
	var given: Array[Dictionary] = []
	var weighted: Array[Dictionary] = []
	for reward: Dictionary in box.rewards:
		if not USE.class_matches(reward.class_ids, class_id): continue
		if int(reward.entity_type_id) == 1: given.append(reward)
		elif int(reward.probability_raw) > 0: weighted.append(reward)
	for index: int in clampi(draws, 1, 10):
		var roll: int = rng.randi_range(0, WHOLE - 1)
		for reward: Dictionary in weighted:
			roll -= int(reward.probability_raw)
			if roll < 0:
				given.append(reward)
				break
	return {"ok":true, "rewards":given}
