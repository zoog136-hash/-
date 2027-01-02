extends RefCounted
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const BOX_REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
## Boxes bought from converted cash-store offers. Their contents are read from
## the installed original 523 definitions (LuckyBagClass / SelectReward), never
## from notices: notices only supplied the KRW price. Rewards are delivered to
## the existing game owners: cards -> card collection, known items -> inventory
## (physical instances for equipment), and nested boxes -> openable boxes.
const LOOKUP = preload("res://scripts/catalog_item_lookup.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const ITEM_LABEL = preload("res://scripts/ui/source523_item_identity.gd")
const NATIVE_STACK = preload("res://scripts/loot/current523_native_stack.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const ITEM_INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const LEGACY_REFS = preload("res://scripts/loot/legacy_item_migration523.gd")
const EXACT_GRANT = preload("res://scripts/loot/exact523_grant_key.gd")
const ITEM_EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const ORIGINAL_USES = preload("res://scripts/loot/original_item_uses523.gd")
const ENCHANT_BOOK = preload("res://scripts/crafting/patch523_enhance_source_book.gd")
const ADVANCED_POWDER_ID: int = 117544
const MASTERY_TICKET_ID: int = 184652
## 기사단의 증표: crafts pay it from its original stack only (patch523_rules).
const KNIGHT_TOKEN_ID: int = 215394
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const TAG: String = "twilight-cash-package"
const ITEM_TAG: String = "twilight-cash-package-item"
const CARD_CATEGORIES: Dictionary = {1:"변신", 2:"마법인형", 98:"성물"}
const ALL_CLASSES: int = 10000
const SELECT_REWARD_TYPE: int = 111
const ITEM_REWARD_TYPE: int = 2
const MAX_DEPTH: int = 8
const GOTCHA_UNIT: int = 35
const BUFF_CARD_UNIT: int = 33
const SPELL_DECK: int = 41
const SKILL_EXTRA = preload("res://scripts/cards/skill_card_extra523.gd")
static var _skill_books: Dictionary = {}
static var _skill_book_generation: int = -1
static var _skill_bonus_ids: Dictionary = {}
const LIMIT: int = 9007199254740991
static var _definitions: Dictionary = {}
static var _emptied: Dictionary = {}
## Definitions put away by seal(): item id -> [unpacked size, zstd bytes]. The
## shop reads every box while it binds its goods; afterwards one box at a time
## is asked, when it is opened or its contents are shown.
static var _sealed: Dictionary = {}
## The last few sealed definitions read again, oldest first.
static var _reopened: Dictionary = {}
const REOPENED_LIMIT: int = 24
static var _building: Dictionary = {}
static var _names: Dictionary = {}
static var rng: RandomNumberGenerator = RandomNumberGenerator.new()
static var busy: bool = false

static func reset() -> void:
	_definitions.clear()
	_sealed.clear()
	_reopened.clear()
	_emptied.clear()
	_building.clear()
	_names.clear()
	_skill_books.clear()

static func available() -> bool:
	return not SOURCE.identity().is_empty() and not CashMarket.data().is_empty()

static func integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value))

## Borrow columns only for a single install from the complete, verified table.
## No source model, name, or column survives that synchronous traversal.
class OfferLookup extends LOOKUP.CashInstallScope:
	var generation: int
	var descriptions: PackedFloat64Array
	var grades: PackedFloat64Array
	var weights: PackedFloat64Array
	var by_id: Dictionary = {}
	var projected: int = 0
	var repeated: int = 0
	func _init(sources: Array) -> void:
		super(sources)
		generation = SOURCE.cache_generation()
		var count: int = SOURCE.row_count("ItemClass")
		var ids: Variant = SOURCE.column("ItemClass", "DescID")
		var ranks: Variant = SOURCE.column("ItemClass", "GradeID")
		var mass: Variant = SOURCE.column("ItemClass", "Weight")
		if ids is PackedFloat64Array and ranks is PackedFloat64Array and mass is PackedFloat64Array \
				and ids.size() == count and ranks.size() == count and mass.size() == count:
			descriptions = ids
			grades = ranks
			weights = mass
	func fields(id: int) -> Dictionary:
		if not active or descriptions.is_empty() or generation != SOURCE.cache_generation():
			return SOURCE.row("ItemClass", id)
		if by_id.has(id):
			repeated += 1
			return by_id[id]
		var positions: PackedInt32Array = SOURCE.related_indices("ItemClass", "ID", id)
		if positions.size() != 1 or positions[0] < 0 or positions[0] >= descriptions.size():
			return SOURCE.row("ItemClass", id)
		var at: int = positions[0]
		var row := {"DescID":descriptions[at], "GradeID":grades[at], "Weight":weights[at]}
		projected += 1
		by_id[id] = row
		return row

static func _offer_item(item_id: int, lookup: LOOKUP.CashInstallScope) -> Dictionary:
	if lookup is OfferLookup: return lookup.fields(item_id)
	return SOURCE.row("ItemClass", item_id)

static func label(item_id: int, lookup: LOOKUP.CashInstallScope = null) -> String:
	var item: Dictionary = _offer_item(item_id, lookup)
	if item.is_empty(): return ""
	var text: String = str(SOURCE.row("DescData_Korean", int(item.get("DescID", 0))).get("Description", "")).strip_edges()
	return text

static func bonus_values(item_id: int) -> Dictionary:
	var out: Dictionary = {}
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if bonus.is_empty(): continue
		var type: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		var key: String = str(type.get("Name", ""))
		if key.is_empty(): continue
		if not out.has(key): out[key] = []
		out[key].append(bonus.get("Value"))
	return out

## Original box rule for one ItemClass, or {} when the item is not a box.
static func definition(item_id: int) -> Dictionary:
	if _definitions.has(item_id): return _definitions[item_id]
	if _sealed.has(item_id): return _reopen(item_id)
	# A box nested in itself (directly or deeper) reads as no box while its
	# own definition is being built.
	if _building.has(item_id): return {}
	_building[item_id] = true
	var result: Dictionary = _definition(item_id)
	_building.erase(item_id)
	_definitions[item_id] = result
	return result

## Puts the definitions read so far away as bytes (5.6 MB of small rows).
static func seal() -> void:
	for item_id: int in _definitions.keys():
		var spec: Dictionary = _definitions[item_id]
		if spec.is_empty(): continue
		var bytes: PackedByteArray = var_to_bytes(spec)
		# slice: compress() leaves the room of the unpacked size behind.
		_sealed[item_id] = [bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD).slice(0)]
		_definitions.erase(item_id)

static func _reopen(item_id: int) -> Dictionary:
	if not _reopened.has(item_id):
		var held: Array = _sealed[item_id]
		if _reopened.size() >= REOPENED_LIMIT: _reopened.erase(_reopened.keys()[0])
		_reopened[item_id] = bytes_to_var((held[1] as PackedByteArray).decompress(held[0], FileAccess.COMPRESSION_ZSTD))
	return _reopened[item_id]

## Items whose definition was read, boxes or not.
static func read_items() -> Array:
	return _definitions.keys() + _sealed.keys()

static func _definition(item_id: int) -> Dictionary:
	var result: Dictionary = {}
	if item_id > 0 and not SOURCE.identity().is_empty():
		var values: Dictionary = bonus_values(item_id)
		var bags: Array = values.get("LuckyBagClassID", [])
		var selects: Array = values.get("SelectRewardClassID", [])
		if bags.size() == 1 and selects.is_empty() and integer(bags[0]):
			result = _bag(item_id, int(bags[0]))
		elif selects.size() == 1 and bags.is_empty() and integer(selects[0]):
			result = _select(item_id, int(selects[0]))
		elif bags.is_empty() and selects.is_empty() and values.get("MarketPurchaseID", []).size() == 1 and integer(values.MarketPurchaseID[0]):
			result = _gotcha(item_id, int(values.MarketPurchaseID[0]))
	return _without_removed(result)

## User decision 2026-12-08: entries without a 523 supplier route
## (cash_box_removed523.gd) are taken out of bag and selection boxes; a bag's
## remaining weighted entries keep their own original weights. They are kept
## apart as "removed_entries" only so that _walk still registers their
## catalog record (stacks a player already holds keep loading and stay
## deletable). A box left with no entry is no box (definition {}), and the
## same rule removes it from the boxes that contain it (coordinator decision
## 2026-12-08: emptied boxes are taken out the same way, in cascade).
static func _without_removed(spec: Dictionary) -> Dictionary:
	if spec.is_empty() or spec.get("kind") not in ["bag", "select"]: return spec
	var kept: Array = []
	var removed: Array = []
	for entry: Dictionary in spec.entries:
		if removed_item(int(entry.item_class_id)): removed.append(entry)
		else: kept.append(entry)
	if removed.is_empty(): return spec
	if kept.is_empty():
		_emptied[int(spec.item_class_id)] = removed.map(func(entry: Dictionary) -> int: return int(entry.item_class_id))
		return {}
	var result: Dictionary = spec.duplicate()
	result["entries"] = kept
	result["removed_entries"] = removed
	return result

## Boxes whose every entry was removed (item id -> removed item ids), as the
## definitions read so far found them.
static func emptied_boxes() -> Dictionary:
	return _emptied.duplicate(true)

## An item the boxes no longer give: on the removal list, or a box that the
## removal emptied (its own definition is read first, so a chain cascades).
static func removed_item(item_id: int) -> bool:
	if BOX_REMOVED.item(item_id): return true
	if not _sealed.has(item_id): definition(item_id)
	return _emptied.has(item_id)

static func _bag(item_id: int, bag_id: int) -> Dictionary:
	var bag: Dictionary = SOURCE.row("LuckyBagClass", bag_id)
	if bag.is_empty(): return {}
	var entries: Array = []
	for row: Dictionary in SOURCE.related("LuckyBagEntityView", "LuckyBagClassID", bag_id):
		var kind: int = int(row.get("LuckyBagEntityTypeID", -1))
		if kind not in [0, 1] or not integer(row.get("ItemAmount")) or int(row.ItemAmount) < 1: return {}
		entries.append({"entity_id":int(row.ID), "item_class_id":int(row.ItemClassID), "amount":int(row.ItemAmount),
			"given":kind == 1, "probability":int(row.get("Probability", 0)), "limit_class":int(row.get("LimitClass", ALL_CLASSES)),
			"bless":int(row.get("ItemBlessCodeID", 1)), "enchant":int(row.get("ItemEnchant", 0))})
	if entries.is_empty(): return {}
	return {"kind":"bag", "item_class_id":item_id, "lucky_bag_class_id":bag_id, "entries":entries}

static func _select(item_id: int, reward_id: int) -> Dictionary:
	var root: Dictionary = SOURCE.row("Reward", reward_id)
	if int(root.get("RewardTypeID", -1)) != SELECT_REWARD_TYPE: return {}
	var group: Dictionary = SOURCE.row("SelectReward", int(root.get("RewardClassID", 0)))
	if group.is_empty(): return {}
	var entries: Array = []
	for link: Dictionary in SOURCE.related("SelectRewardEntity", "SelectRewardID", int(group.ID)):
		var reward: Dictionary = SOURCE.row("Reward", int(link.get("RewardID", 0)))
		if int(reward.get("RewardTypeID", -1)) != ITEM_REWARD_TYPE or not integer(reward.get("Amount")) or int(reward.Amount) < 1: continue
		entries.append({"entity_id":int(link.ID), "reward_id":int(reward.ID), "item_class_id":int(reward.RewardClassID),
			"amount":int(reward.Amount), "class_id":int(reward.get("CharacterClassID", 0)), "bless":int(reward.get("ItemBlessCodeID", 1))})
	if entries.is_empty(): return {}
	return {"kind":"select", "item_class_id":item_id, "reward_id":reward_id, "select_reward_id":int(group.ID),
		"root_class_id":int(root.get("CharacterClassID", 0)), "max":int(group.get("SelectMaxCount", 1)), "entries":entries}

## Original card draw pack: the item runs a market purchase whose products are
## GotChaClass draws (Unit 35). Deck 41 outcomes join the skill card deck as cards.
static func _gotcha(item_id: int, purchase_id: int) -> Dictionary:
	var draws: Array = []
	for link: Dictionary in SOURCE.related("MarketPurchaseProduct", "MarketPurchaseID", purchase_id):
		var product: Dictionary = SOURCE.row("MarketProduct", int(link.get("MarketProductID", 0)))
		if int(product.get("UnitID", 0)) != GOTCHA_UNIT or not integer(product.get("Amount")) or int(product.Amount) < 1: return {}
		var entries: Array = []
		var total: int = 0
		var source_rows: Array[Dictionary] = SOURCE.related("GotChaEntityView", "GotChaClassID", int(product.ClassID))
		var plain: Array = []
		for row: Dictionary in source_rows: plain.append({"card_id":int(row.get("ClassID", 0)), "weight":int(row.get("Probability", 0)), "grade_id":int(row.get("Grade", 0))})
		# TWILIGHT 근사: extra skill cards join their grade (skill_card_extra523.gd).
		var extra: Dictionary = SKILL_EXTRA.pool_plan(int(product.ClassID), plain)
		var rows: Array = source_rows.duplicate()
		for index: int in rows.size():
			if not extra.is_empty():
				rows[index] = (rows[index] as Dictionary).duplicate()
				rows[index]["Probability"] = int(extra.weights[index])
		for added: Dictionary in extra.get("added", []):
			rows.append({"ID":0, "UnitID":BUFF_CARD_UNIT, "ClassID":int(added.card_id), "Probability":int(added.weight), "approximation":SKILL_EXTRA.APPROXIMATION})
		for row: Dictionary in rows:
			if int(row.get("UnitID", 0)) != BUFF_CARD_UNIT or int(row.get("Probability", 0)) <= 0: return {}
			var card: Dictionary = SOURCE.row("BuffCard", int(row.ClassID))
			var deck: int = int(card.get("BuffCardDeckID", 0))
			if deck == SPELL_DECK:
				# Original skill card: delivered as a card of the skill card deck;
				# the book names the skill the card teaches (skill_card523).
				var book: int = skill_book_for(int(row.ClassID))
				if book <= 0: return {}
				entries.append({"entity_id":int(row.ID), "spell_card_id":int(row.ClassID), "probability":int(row.Probability), "amount":1, "item_class_id":book})
			elif CARD_CATEGORIES.has(deck):
				entries.append({"entity_id":int(row.ID), "card_id":int(row.ClassID), "probability":int(row.Probability), "amount":1, "item_class_id":0})
			else: return {}
			total += int(row.Probability)
		if entries.is_empty() or total <= 0: return {}
		draws.append({"gotcha_class_id":int(product.ClassID), "count":int(product.Amount), "total":total, "entries":entries})
	if draws.is_empty(): return {}
	var flat: Array = []
	for draw: Dictionary in draws: flat.append_array(draw.entries)
	return {"kind":"gotcha", "item_class_id":item_id, "market_purchase_id":purchase_id, "draws":draws, "entries":flat}

## The original skill book item carrying one Spell BuffCard. Prefers the plain
## account-bound "(각인)" variant over event/clan-merchant/unused copies.
static func skill_book_for(card_id: int) -> int:
	if SOURCE.verified_key().is_empty(): return 0
	var bonus_ids: Array = buff_card_bonus_ids(card_id)
	if _skill_books.has(card_id): return int(_skill_books[card_id])
	var best: int = 0
	var best_rank: int = 1 << 30
	for bonus_id: int in bonus_ids:
		for link: Dictionary in SOURCE.related("ItemBonus", "BonusID", bonus_id):
			var id: int = int(link.ItemClassID)
			var item: Dictionary = SOURCE.row("ItemClass", id)
			if item.is_empty() or item.get("TestItem",true) or not str(item.get("ServiceRegionCode","")).is_empty(): continue
			if SOURCE.row("ItemCategory",int(item.CategoryID)).get("Name") != "BuffCardDrawer" or link.get("IsPossession",true): continue
			var raw: String = str(item.get("Name", ""))
			var rank: int = 0
			for tag: String in ["이벤트", "혈맹상인", "미사용", "테스트", "삭제", "판매", "현상범"]:
				if raw.contains(tag): rank += 10
			if not raw.contains("(각인)"): rank += 1
			if rank < best_rank or (rank == best_rank and id < best):
				best = id
				best_rank = rank
	_skill_books[card_id] = best
	return best

static func buff_card_bonus_ids(card_id: int) -> Array:
	if _skill_book_generation != SOURCE.cache_generation():
		_skill_bonus_ids = _build_skill_bonus_index()
		_skill_books.clear()
		_skill_book_generation = SOURCE.cache_generation()
	return _skill_bonus_ids.get(card_id, [])

## Group the original Bonus rows once. Linked ItemClass records are still
## compared only for requested cards, in the same source order and rank.
static func _build_skill_bonus_index() -> Dictionary:
	var type_id: int = 0
	for row: Dictionary in SOURCE.rows("BonusType"):
		if row.get("Name") == "BuffCardID": type_id = int(row.ID)
	if type_id <= 0: return {}
	var grouped: Dictionary = {}
	for bonus: Dictionary in SOURCE.related("Bonus", "BonusTypeID", type_id):
		if not integer(bonus.get("Value")): continue
		var card_id: int = int(bonus.Value)
		if not grouped.has(card_id): grouped[card_id] = []
		grouped[card_id].append(int(bonus.ID))
	return grouped

static func skill_draw_allows_class(card: Dictionary, class_id: int) -> bool:
	if class_id <= 0 or int(card.get("BuffCardDeckID",0)) != SPELL_DECK: return false
	for limit: Dictionary in SOURCE.related("SpellLearnLimit","SpellClassID",int(card.get("SpellClassID",0))):
		if int(limit.get("ClassID",0)) == class_id and limit.get("IsTutorialSpell") == false: return true
	return false

static func roll_gotcha(spec: Dictionary, random: RandomNumberGenerator) -> Array:
	var rewards: Array = []
	for draw: Dictionary in spec.draws:
		for unused: int in range(int(draw.count)):
			var pick: int = random.randi_range(1, int(draw.total))
			for entry: Dictionary in draw.entries:
				pick -= int(entry.probability)
				if pick <= 0:
					rewards.append(entry)
					break
	return rewards

## 뽑기팩 bonus card (user 523.1260 "뽑기팩은 보너스 포함 11장", TWILIGHT 근사):
## a 변신/마법인형/성물 뽑기팩 whose original products draw exactly ten cards
## draws one more from the same original pool and weights. The bonus card is
## the 11th result ("bonus": true) and takes BM_Gacha's own bonus cell
## (Card_10, 보너스 mark). Half packs (5), single cards, 11-draw products and
## skill card packs are unchanged; roll_gotcha keeps the original count.
const PACK_MARK: String = "뽑기팩"
const PACK_BONUS_DRAWS: int = 1
const PACK_BONUS_BASE: int = 10

## Bonus draws for a pack: PACK_BONUS_DRAWS for a ten-card 변신/마법인형/성물
## 뽑기팩, else 0.
static func pack_bonus_draws(original_name: String, category: String, count: int) -> int:
	return PACK_BONUS_DRAWS if original_name.contains(PACK_MARK) and category in CARD_CATEGORIES.values() and count == PACK_BONUS_BASE else 0

## Bonus draws of an original gotcha box spec (see pack_bonus_draws).
static func gotcha_bonus_draws(spec: Dictionary) -> int:
	if spec.get("kind") != "gotcha" or spec.get("draws", []).is_empty(): return 0
	var count: int = 0
	var category: String = ""
	for draw: Dictionary in spec.draws:
		count += int(draw.count)
		for entry: Dictionary in draw.entries:
			var card: Dictionary = SOURCE.row("BuffCard", int(entry.get("card_id", 0)))
			var deck_category: String = str(CARD_CATEGORIES.get(int(card.get("BuffCardDeckID", 0)), ""))
			if int(entry.get("spell_card_id", 0)) > 0 or deck_category.is_empty() or (not category.is_empty() and deck_category != category): return 0
			category = deck_category
	return pack_bonus_draws(str(SOURCE.row("ItemClass", int(spec.get("item_class_id", 0))).get("Name", "")), category, count)

## The original draws plus the pack's bonus cards (from the last product's
## pool, marked "bonus": true).
static func roll_gotcha_with_bonus(spec: Dictionary, random: RandomNumberGenerator) -> Array:
	var rewards: Array = roll_gotcha(spec, random)
	var bonus: int = gotcha_bonus_draws(spec)
	if bonus <= 0: return rewards
	var last: Dictionary = spec.draws.back()
	for drawn: Dictionary in roll_gotcha({"draws":[{"count":bonus, "total":last.total, "entries":last.entries}]}, random):
		var marked: Dictionary = drawn.duplicate()
		marked["bonus"] = true
		rewards.append(marked)
	return rewards

static func _card_target(world, card_id: int) -> Dictionary:
	var card: Dictionary = SOURCE.row("BuffCard", card_id)
	var category: String = str(CARD_CATEGORIES.get(int(card.get("BuffCardDeckID", 0)), ""))
	if category.is_empty(): return {}
	var candidates: Array = []
	for row: Dictionary in world.catalog_db.get(category, []):
		if int(row.get("source_card_id", -1)) == card_id and row.get("source") in ["lineagem_base508", "lineagem_patch523"]: candidates.append(row)
	if candidates.size() != 1: return {}
	return {"kind":"card", "category":category, "card_id":card_id, "record":candidates[0]}

static func is_package(item_id: int) -> bool:
	return _sealed.has(item_id) or not definition(item_id).is_empty()

static func card_reference(item_id: int) -> Dictionary:
	var cards: Array = bonus_values(item_id).get("BuffCardID", [])
	if cards.size() != 1 or not integer(cards[0]): return {}
	var card: Dictionary = SOURCE.row("BuffCard", int(cards[0]))
	var category: String = str(CARD_CATEGORIES.get(int(card.get("BuffCardDeckID", 0)), ""))
	if category.is_empty(): return {}
	return {"card_id":int(cards[0]), "category":category}

## Same TWILIGHT estimate as native 523 records (item_weight_rules.json
## current523_source_weight: ceil(raw * numerator / denominator)).
## The rules file is part of the build: read once.
static var _weight_policy: Dictionary = {}
static func _weight(item_id: int, lookup: LOOKUP.CashInstallScope = null) -> int:
	var raw: Variant = _offer_item(item_id, lookup).get("Weight", 0)
	if not integer(raw) or int(raw) <= 0: return 0
	if _weight_policy.is_empty():
		var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/item_weight_rules.json"))
		_weight_policy = {"policy":rules.get("current523_source_weight", {}) if rules is Dictionary else {}}
	var policy: Dictionary = _weight_policy.policy
	var numerator: int = int(policy.get("points_numerator", 3))
	var denominator: int = maxi(1, int(policy.get("source_units_denominator", 351)))
	return int((int(raw) * numerator + denominator - 1) / denominator)

static func _grade(item_id: int, lookup: LOOKUP.CashInstallScope = null) -> String:
	var grade: int = int(_offer_item(item_id, lookup).get("GradeID", 1))
	return str({1:"일반", 2:"고급", 3:"희귀", 4:"영웅", 5:"전설", 6:"신화", 7:"유일"}.get(grade, "일반"))

static func _summary(item_id: int, lookup: LOOKUP.CashInstallScope = null) -> String:
	var spec: Dictionary = definition(item_id)
	if spec.is_empty(): return RETIRED_ITEMS.REASON
	var lines: Array[String] = []
	if spec.kind == "gotcha":
		var count: int = 0
		for draw: Dictionary in spec.draws: count += int(draw.count)
		return "원본 카드 뽑기 %d회 · 카드 %d종 중 원본 확률로 획득\n원본523 GotCha 정의 · 원작 현금 상점 경로" % [count, spec.entries.size()]
	if spec.kind == "select": lines.append("구성품 중 1종 선택하여 획득")
	else:
		var weighted: bool = false
		for entry: Dictionary in spec.entries:
			if not entry.given: weighted = true
		lines.append("구성품 모두 획득" if not weighted else "정해진 확률에 따라 구성품 획득")
	var seen: Dictionary = {}
	for entry: Dictionary in spec.entries:
		var text: String = "- %s %d개" % [label(int(entry.item_class_id), lookup), int(entry.amount)]
		if seen.has(text): continue
		seen[text] = true
		if seen.size() > 12:
			lines.append("- 외 %d종" % (spec.entries.size() - 12))
			break
		lines.append(text)
	return "\n".join(lines) + "\n원본523 상자 정의 · 원작 현금 상품을 TWILIGHT 다이아로 구매"

## Inventory name for an original item. Keeps an existing different item intact.
static func _box_name(world, item_id: int, lookup: LOOKUP.CashInstallScope = null) -> String:
	if _names.has(item_id): return _names[item_id]
	var name: String = label(item_id, lookup)
	var existing: Dictionary = _find_record(world,name,"",lookup)
	if not existing.is_empty() and not (existing.get("source") in [TAG, ITEM_TAG] and int(existing.get("source_item_class_id", 0)) == item_id):
		name = "%s · 상점#%d" % [name, item_id]
	_names[item_id] = name
	return name

static func _register(world, record: Dictionary, lookup: LOOKUP.CashInstallScope = null) -> Dictionary:
	if RETIRED_ITEMS.record(record): return {}
	var existing: Dictionary = _find_record(world,str(record.name),"",lookup)
	if not existing.is_empty(): return existing
	world.item_db.append(record.duplicate(true))
	world.catalog_db["아이템"].append(record)
	if lookup != null:
		lookup.note_append(world.item_db)
		lookup.note_append(world.catalog_db["아이템"])
	return record

static func box_record(world, item_id: int) -> Dictionary:
	return _box_record(world,item_id,null)

static func _box_record(world, item_id: int, lookup: LOOKUP.CashInstallScope) -> Dictionary:
	if RETIRED_ITEMS.item(item_id): return {}
	var name: String = _box_name(world, item_id,lookup)
	# Already registered: the record _register would return (no summary rebuild).
	var existing: Dictionary = _find_record(world,name,"",lookup)
	if not existing.is_empty(): return existing
	return _register(world, {"name":name, "grade":_grade(item_id, lookup), "type":"상자", "slot":"consumable", "stackable":true,
		"weight":_weight(item_id, lookup), "source_weight_origin":"current523_original_estimate", "droppable":false, "sellable":false, "source":TAG, "source_item_class_id":item_id,
		"sourceId":"cash523:%d" % item_id, "cash_package":true, "desc":_summary(item_id, lookup)},lookup)

## Where one original reward item goes in TWILIGHT.
## The registered native record of `item_id` as its definition gives it.
## item_register baked exactly that record (definition.native_record) into
## the native item templates; reading it back by ID replaces describing the
## whole original item again (~1.2 ms each, ~0.6 s for the 521 shop box
## items at start). Without a bound template for the ID the definition is
## described as before. tests/cash_install_template_base_test.gd compares
## both paths for every item the install reaches.
static var use_templates: bool = true
static func _native_definition(item_id: int) -> Dictionary:
	if use_templates:
		var store: Object = NATIVE_FIELDS._store
		if store != null and store.has_method("record"):
			var baked: Variant = store.record(str(item_id))
			if baked is Dictionary and not (baked as Dictionary).is_empty():
				return {"native_record": baked}
	return DROPS.definition_id(str(item_id))

static func _native_variant(item_id: int) -> Dictionary:
	var definition: Dictionary = _native_definition(item_id)
	var base: Dictionary = definition.get("native_record", {})
	if base.is_empty() or definition.get("excluded") == true: return {}
	return DROPS.variant_item(base, 1)

static func _native_supply_matches(world, item_id: int, record: Dictionary) -> bool:
	var supply: String = str(NATIVE_STACK.supply_profile(record).get("kind", ""))
	# Advanced powder already has a shared physical owner for hunting, shop
	# claims, refinement and titles. Other plain storage owners stay in use.
	# The return scrolls (#239, #126424, ...) are used from their exact
	# original Normal stack through their own ItemBonus return contract
	# (92a0ad96, 2026-12-10, which removed their name-only records): a box
	# gives that stack, not a new bare-name record of the same item.
	if supply == "storage" and not ITEM_EFFECTS.return_contract(record).is_empty(): return _native_variant_matches(world, record)
	# The original enchant scrolls (#6401, #6411, ...) are used from their
	# own stack through the enhancement rule (58f012ca removed their name-only
	# records): a box gives that stack, not a new bare-name record.
	# Not for the entries the 2026-12-08 box removal took out (cash_box_removed523):
	# their held stacks keep loading through their own cash523 record.
	# 빛나는 장비 강화 주문서 #320802 left that list (user decision 2026-12-20)
	# and is given here as its original stack.
	if supply == "storage" and not BOX_REMOVED.item(item_id) and ENCHANT_BOOK.declares_scroll(record): return _native_variant_matches(world, record)
	# Items used through original_item_uses523 (그랑카인의 신탁서 #352344):
	# it takes their original stack only.
	if supply == "storage" and not BOX_REMOVED.item(item_id) and not ORIGINAL_USES.profile(record).is_empty(): return _native_variant_matches(world, record)
	if supply.is_empty() or (supply == "storage" and not item_id in [ADVANCED_POWDER_ID, KNIGHT_TOKEN_ID] and not item_id in ITEM_INVENTORY.SHARED_SHOP_MATERIAL_IDS): return false
	return _native_variant_matches(world, record)

static func _native_variant_matches(world, record: Dictionary) -> bool:
	return DROPS.matches(world._catalog_item_from_source_id(str(record.get("sourceId", ""))), record)

static func native_record(world, item_id: int) -> Dictionary:
	var record: Dictionary = _native_variant(item_id)
	return record if not record.is_empty() and not DROPS.equipment(record) and _native_supply_matches(world, item_id, record) else {}

## Use one owner for the same ItemClass after comparing both draw rules.
static func shared_draw_pack(world: Node, item_id: int) -> Dictionary:
	var shop: Variant = world.get("source_shop")
	if shop == null: return {}
	var tickets: RefCounted = shop.inventory_tickets
	if tickets.loaded_sha.is_empty() or not tickets.problem.is_empty() or tickets.model_input_identity.get("archive") != SOURCE.identity(): return {}
	var native: Dictionary = tickets.ticket(item_id)
	if native.is_empty() or native.get("source_delete_time",true) or native.get("cannot_extend_expiry",false) or native.has("original_mileage"): return {}
	var market: int = int(native.market_id)
	var purchase: Dictionary = SOURCE.row("MarketPurchase_Korean",market)
	# Some packs repeat the same default dates under different row IDs.
	if not _same_market_date(int(purchase.get("EffectiveFromId",0)),1) \
			or not _same_market_date(int(purchase.get("EffectiveToId",0)),3) \
			or (purchase.get("OnSale") != true and tickets.document.get("redeem_owned_when_market_not_on_sale") != true) \
			or not SOURCE.related("MarketPurchaseServerLimitGroup","MarketPurchaseID",market).is_empty(): return {}
	var cash: Dictionary = definition(item_id)
	if cash.get("kind") != "gotcha" or cash.get("market_purchase_id") != market or cash.draws.size() != native.grants.size(): return {}
	var shared_deck: int = 0
	for index: int in cash.draws.size():
		var draw: Dictionary = cash.draws[index]
		var grant: Dictionary = native.grants[index]
		if draw.gotcha_class_id != grant.pool_id or draw.count != grant.count or draw.total != 1000000: return {}
		var original: Array = SKILL_EXTRA.ticket_entries(int(grant.pool_id),tickets.pool_entries(int(grant.pool_id)))
		if original.size() != draw.entries.size(): return {}
		for outcome_index: int in original.size():
			var outcome: Dictionary = draw.entries[outcome_index]
			var card_id: int = int(outcome.get("spell_card_id",outcome.get("card_id",0)))
			var candidate: Dictionary = original[outcome_index]
			if card_id <= 0 or card_id != int(candidate.card_id) or int(outcome.probability) != int(candidate.weight): return {}
			var card: Dictionary = SOURCE.row("BuffCard",card_id)
			var deck: int = int(card.get("BuffCardDeckID",0))
			if deck != SPELL_DECK:
				var category: String = CARD_CATEGORIES.get(deck,"")
				if category.is_empty() or card.get("GradeID") != candidate.get("grade_id") or card.get("ServerLimitSetID") != 0 \
						or card.get("StartDateTimeID") != 0 or card.get("EndDateTimeID") != 0: return {}
				var identities: Dictionary = world.card_draw_fusion.known_ids.get(category,{})
				if identities.has("source:m523:%d:%d" % [deck,card_id]) == identities.has("source:m508:%d:%d" % [deck,card_id]): return {}
			if shared_deck != 0 and shared_deck != deck: return {}
			shared_deck = deck
	var record: Dictionary = native_record(world,item_id)
	return record if NATIVE_STACK.draw_ticket_profile(record).get("kind") == "draw_ticket" else {}

static func _same_market_date(id: int, default_id: int) -> bool:
	if id == default_id: return true
	if id <= 0: return false
	var endpoint: Dictionary = SOURCE.row("DateTimes_Korean",id)
	if endpoint.is_empty(): return false
	var expected: Dictionary = SOURCE.row("DateTimes_Korean",default_id)
	for field: String in ["Year","Month","Day","Hour","Minute"]:
		if endpoint.get(field) != expected.get(field): return false
	return true

## A guaranteed box can share stock when both routes give exactly the same
## original rows and every output already has the same physical owner.
static func shared_inventory_package(world: Node, item_id: int) -> Dictionary:
	var cash: Dictionary = definition(item_id)
	if cash.get("kind") == "gotcha": return shared_draw_pack(world,item_id)
	if cash.get("kind") != "bag": return {}
	var record: Dictionary = native_record(world,item_id)
	if record.is_empty() or not NATIVE_FIELDS.field(record,"source_is_stackable",false) \
			or NATIVE_FIELDS.has_field(record,"source_delete_time_raw") or record.get("source_delete_time_unresolved",false) \
			or record.has("source_start_time_raw") or record.has("source_end_time_raw"): return {}
	if not NATIVE_FIELDS.field(record,"source_class_ids",[]).is_empty() or NATIVE_FIELDS.field(record,"source_level_limit_min",0) != 0 \
			or NATIVE_FIELDS.field(record,"source_level_limit_max",0) != 0: return {}
	var spec: Dictionary = NATIVE_STACK.profile(record).get("spec",{})
	var requirements: Dictionary = spec.get("item_requirements",{})
	if spec.get("kind") != "guaranteed_bag" or spec.get("activation_status") != "unrestricted" \
			or spec.get("lucky_bag_class_id") != cash.lucky_bag_class_id or spec.rewards.size() != cash.entries.size() \
			or requirements.get("targetting_type_id") != 1 or requirements.get("service_region_code") != "" \
			or requirements.get("can_use_when_invisible") != true or spec.get("consume_delay_ms",0) != 0 \
			or not spec.get("approx_possession_limits",[]).is_empty(): return {}
	for index: int in cash.entries.size():
		var entry: Dictionary = cash.entries[index]
		var reward: Dictionary = spec.rewards[index]
		var classes: Array = [] if entry.limit_class == ALL_CLASSES else [entry.limit_class]
		if not entry.given or entry.entity_id != reward.source_entity_id or entry.item_class_id != reward.item_class_id \
				or entry.amount != reward.amount or reward.get("entity_type_id") != 1 or reward.get("class_ids") != classes \
				or entry.bless != 1 or entry.enchant != 0 or reward.bless_raw != 1 or reward.enchant != 0: return {}
		var id: int = int(entry.item_class_id)
		if id == ADVANCED_POWDER_ID or id in ITEM_INVENTORY.SHARED_SHOP_MATERIAL_IDS:
			if native_record(world,id).is_empty(): return {}
		elif shared_draw_pack(world,id).is_empty(): return {}
	return record

## Old cash packages used a name-keyed balance before the native owner
## existed. Rebind exact registered cash IDs with equivalent rules. Validate
## as one inventory change before publishing it. The same applies to a plain
## "cash523:<id>" item that left the 2026-12-08 removal (cash_box_removed523
## RETURNED, e.g. 빛나는 장비 강화 주문서 #320802): its stack becomes the
## original 523 stack with the same quantity. A locked stack is left as it is
## (it still loads under its own record), as for the boxes.
static func reconcile_package_stock(world: Node) -> void:
	if SOURCE.identity().is_empty() or NATIVE_STACK.busy or world.source_item_save_blocked or world.quest_service.save_blocked: return
	var separate: Dictionary = {}
	for entry: Variant in world.item_instances.values():
		if entry is Dictionary: separate[entry.get("name","")] = true
	var locks: Dictionary = world.ui_preferences.get("item_locks",{})
	for ref: String in locks:
		if locks[ref]: separate[ref.get_slice("@@@",0)] = true
	var bag: Dictionary = world.inventory
	var instances: Dictionary = world.item_instances
	var renamed: Dictionary = {}
	for key: String in world.inventory:
		if separate.has(key) or world.enhancement_levels.has(key) or not integer(bag[key]) or int(bag[key]) < 1: continue
		var saved: Dictionary = world._find_catalog_item_record(key)
		var id: int = int(saved.get("source_item_class_id",0))
		if saved.get("sourceId") != "cash523:%d" % id or saved.get("name") != key: continue
		if saved.has("expires_at") or saved.has("source_expires_at"): continue
		var returned: bool = saved.get("source") == ITEM_TAG and BOX_REMOVED.RETURNED.has(id)
		if saved.get("source") != TAG and not returned: continue
		var native: Dictionary = native_record(world,id) if returned else shared_inventory_package(world,id)
		# The mastery option change ticket is spent from its own original stack
		# (mastery_native_payment), which native_record leaves to that owner.
		if returned and id == MASTERY_TICKET_ID:
			native = _native_variant(id)
			if not native.is_empty() and not _native_variant_matches(world,native): native = {}
		if native.is_empty() or world._item_locked(native.name): continue
		var amount: int = int(bag[key])
		var before: Variant = bag.get(native.name,0)
		var limit: int = int(SOURCE.row("ItemClass",id).get("MaxStackAmount",0))
		if not integer(before) or int(before) < 0 or int(before) > LIMIT - amount or amount > limit: continue
		var staged: Dictionary = NATIVE_STACK.stage_grant(native,amount,instances,{"kind":"existing_quantity"},true)
		if not staged.get("ok",false): continue
		if renamed.is_empty(): bag = bag.duplicate()
		bag.erase(key)
		bag[native.name] = int(before) + amount
		instances = staged.item_instances
		renamed[key] = native.name
	if renamed.is_empty() or world._save_game(true,{"inventory":bag,"item_instances":instances},{},true) != OK: return
	world.inventory = bag
	world.item_instances = instances
	world.quickslots = LEGACY_REFS._rename_refs(world.quickslots,renamed)
	if world.ui_preferences.has("quickslot_pages"):
		world.ui_preferences.quickslot_pages = LEGACY_REFS._rename_refs(world.ui_preferences.quickslot_pages,renamed)
	world.mark_ownership_changed()

## A pre-November Inven name row (source "inven") granted for original
## ItemClass `item_id` whose name is exactly that 523 item's name (its sourceId
## is that ID, or another ItemClass of the same name: 만능 충전석(각인) #203712
## resolved to the Inven row of #363598):
## the box gives the 523 item through the shared supplier under
## "<name> · 원본#<id>" with a receipt (user principle 2026-12-08 "원본대로,
## 자체 데이터 경로 없음"), never the bare Inven name key. Equipment is a +0
## physical 523 instance (native_equipment), other items need a 523 stack
## owner (native_record); without one the row keeps its earlier reading.
## exact523_grant_key leaves equipment out, so the equipment twins (1,829
## equipment entries of the installed boxes, e.g. 기사단의 투구 (각인) #215724)
## were still issued under the bare Inven name.
static func inven_twin_target(world, item_id: int, row: Dictionary) -> Dictionary:
	if row.get("source") != "inven" or item_id == ADVANCED_POWDER_ID or item_id in ITEM_INVENTORY.SHARED_SHOP_MATERIAL_IDS: return {}
	if not ITEM_INVENTORY.coin_wallet(item_id).is_empty(): return {}
	var equipment: Dictionary = native_equipment(world, item_id)
	var target: Dictionary = {"kind":"native_equipment", "record":equipment} if not equipment.is_empty() else {"kind":"native", "record":native_record(world, item_id)}
	var native_name: String = str(target.record.get("name", ""))
	var at: int = native_name.rfind(" · 원본#")
	if at < 0 or native_name.substr(at + 6) != str(item_id) or LEGACY_REFS.normalize(native_name.substr(0, at)) != LEGACY_REFS.normalize(str(row.get("name", ""))): return {}
	target["name"] = native_name
	return target

## Original native equipment (e.g. Halpas stones, slot relic_item) that the
## shared native supplier can issue as a physical equipment instance.
static func native_equipment(world, item_id: int) -> Dictionary:
	var record: Dictionary = _native_variant(item_id)
	return record if not record.is_empty() and DROPS.equipment(record) and _native_variant_matches(world, record) else {}

## The first catalog record that owns original item `item_id` (not a cash box
## or native record), as a scan of the whole catalog finds it. The owner
## positions are indexed once and extended as rows are appended (install
## and box openings only append); the index is rebuilt when the catalog is
## another array, shrinks or its last indexed row is no longer the same row
## (a removal followed by an append) or after forget_owner_index(), and an
## indexed hit is checked against the row before use (a row changed in place
## falls back to the scan).
static var _owner_rows: Array = []
static var _owner_size: int = 0
static var _owner_last: Variant = null
static var _owner_ids: Dictionary = {}
static var _owner_inven: Dictionary = {}
## Full index builds (tests).
static var owner_index_builds: int = 0

static func _owner_candidate(row: Variant) -> bool:
	return row is Dictionary and not (row.get("source") in [TAG, ITEM_TAG] or bool(row.get("source_m_native_item", false)) or str(row.get("name", "")).contains(" · 원본#"))

static func _owns(row: Dictionary, item_id: int) -> bool:
	return int(row.get("source_item_class_id", -1)) == item_id or int(row.get("source523_shop_item_id", -1)) == item_id or (row.get("source") == "inven" and str(row.get("sourceId", "")) == str(item_id))

## Forget the owner index (after rows were replaced in place with records
## that may own other items: the world's catalog merges). A miss is otherwise
## trusted until the catalog is replaced, shrinks or loses its last row, as
## catalog_item_lookup trusts a remembered name miss.
static func forget_owner_index() -> void:
	_owner_rows = []
	_owner_size = 0
	_owner_last = null
	_owner_ids = {}
	_owner_inven = {}

## The plain first-match scan (the reference the index must equal).
static func _scan_owner(rows: Array, item_id: int) -> Dictionary:
	for row: Variant in rows:
		if _owner_candidate(row) and _owns(row, item_id): return row
	return {}

static func _exact_owner(rows: Array, item_id: int) -> Dictionary:
	if not is_same(_owner_rows, rows) or rows.size() < _owner_size or (_owner_size > 0 and not is_same(rows[_owner_size - 1], _owner_last)):
		_owner_rows = rows
		_owner_size = 0
		_owner_ids = {}
		_owner_inven = {}
		owner_index_builds += 1
	for position: int in range(_owner_size, rows.size()):
		var row: Variant = rows[position]
		if not _owner_candidate(row): continue
		for field: String in ["source_item_class_id", "source523_shop_item_id"]:
			var id: int = int(row.get(field, -1))
			if not _owner_ids.has(id): _owner_ids[id] = position
		if row.get("source") == "inven":
			var sid: String = str(row.get("sourceId", ""))
			if not _owner_inven.has(sid): _owner_inven[sid] = position
	_owner_size = rows.size()
	_owner_last = rows[_owner_size - 1] if _owner_size > 0 else null
	var best: int = mini(int(_owner_ids.get(item_id, rows.size())), int(_owner_inven.get(str(item_id), rows.size())))
	if best < rows.size() and _owner_candidate(rows[best]) and _owns(rows[best], item_id): return rows[best]
	# The indexed record changed in place: scan as before.
	if best < rows.size(): return _scan_owner(rows, item_id)
	return {}

static func resolve(world, item_id: int, allow_native: bool = true) -> Dictionary:
	return _resolve(world,item_id,allow_native,null)

static func _resolve(world, item_id: int, allow_native: bool, lookup: LOOKUP.CashInstallScope) -> Dictionary:
	if RETIRED_ITEMS.item(item_id): return {}
	# Substitute grant (user decision 2026-12-08, cash_box_removed523
	# KEPT_SUBSTITUTES): a box row of 드래곤의 다이아몬드 (각인) #113892
	# gives "드래곤의 다이아몬드 · 원본#549" in the row's own amount.
	var substitute: int = int(BOX_REMOVED.KEPT_SUBSTITUTES.get(item_id, 0))
	if allow_native and substitute > 0:
		var kept: Dictionary = native_record(world, substitute)
		if not kept.is_empty(): return {"kind":"native", "name":str(kept.name), "record":kept, "substituted_from":item_id}
	if PERIOD.MAP.has(item_id) or (allow_native and PERIOD.TARGETS.has(item_id)):
		if not allow_native: return {}
		var period_item: Dictionary = ITEM_INVENTORY.period_record(world,item_id)
		return {"kind":"period_supply","name":period_item.name,"record":period_item} if not period_item.is_empty() else {}
	# A box the removal emptied keeps its box record (a box a player already
	# holds still loads; using it is refused, deleting it works).
	if is_package(item_id) or removed_item(item_id) and _emptied.has(item_id):
		var box: Dictionary = _box_record(world, item_id,lookup)
		return {"kind":"box", "name":box.name, "record":box} if not box.is_empty() else {}
	var card: Dictionary = card_reference(item_id)
	if not card.is_empty():
		var found: Dictionary = _card_target(world, int(card.card_id))
		if not found.is_empty(): return found
	if allow_native and (item_id == ADVANCED_POWDER_ID or item_id in ITEM_INVENTORY.SHARED_SHOP_MATERIAL_IDS):
		var material: Dictionary = native_record(world, item_id)
		if not material.is_empty(): return {"kind":"native", "name":str(material.name), "record":material}
	# Existing TWILIGHT owner: exact original ID first, then the original Korean
	# name. Native 523 records need physical receipts and are not used here.
	var exact: Dictionary = _exact_owner(world.catalog_db.get("아이템", []), item_id)
	if allow_native and exact.get("type") == "문양 재료" and world.has_method("source_symbol_reward_record"):
		var water: Dictionary = world.source_symbol_reward_record(item_id,exact,SOURCE.row("ItemClass",item_id))
		if not water.is_empty(): return {"kind":"symbol_material","name":water.name,"record":water}
	if exact.is_empty():
		var named: Dictionary = _find_record(world,label(item_id, lookup),"",lookup)
		if named.get("type") == "문양 재료" and named.get("source_item_class_id") != item_id: named = {}
		if not named.is_empty() and not named.get("source") in [TAG, ITEM_TAG] and not bool(named.get("source_m_native_item", false)) and not str(named.get("name", "")).contains(" · 원본#"): exact = named
	if not exact.is_empty():
		if RETIRED_ITEMS.record(exact): return {}
		# A TWILIGHT owner that is exactly this 523 item (a catalog twin, the
		# skill-book merchant's bridge book, a stand-in): the box gives the
		# 523 item under its own key with the supplier's receipt, not a second
		# bare key of the same item (user report 2026-12-08).
		if allow_native and EXACT_GRANT.item_class_id(world, str(exact.name), exact, item_id) == item_id:
			var registered: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % item_id)
			return {"kind":"exact_native", "name":str(registered.name), "record":registered}
		if allow_native:
			var twin: Dictionary = inven_twin_target(world, item_id, exact)
			if not twin.is_empty(): return twin
		return {"kind":"item", "name":str(exact.name), "record":exact}
	# Original item with a supported native physical stack (e.g. skill books):
	# delivered as a receipted native instance so its existing use path works.
	# Original mastery option change ticket: the mastery runtime's exact ticket.
	if allow_native and item_id == MASTERY_TICKET_ID and world.get("weapon_mastery") != null:
		var ticket: Dictionary = world.weapon_mastery.reset_ticket.record()
		if not ticket.is_empty() and world.weapon_mastery.reset_ticket.exact(_find_record(world,str(ticket.name),str(ticket.sourceId),lookup)):
			return {"kind":"mastery_ticket", "name":str(ticket.name), "record":ticket}
	if allow_native:
		# The first branch is equipment-only and the second is supply-only.
		# Both used to reopen the same template and project the same record.
		var native: Dictionary = _native_variant(item_id)
		if not native.is_empty():
			if DROPS.equipment(native):
				if _native_variant_matches(world, native): return {"kind":"native_equipment", "name":str(native.name), "record":native}
			elif mastery_spec(item_id).is_empty() and _native_supply_matches(world, item_id, native):
				return {"kind":"native", "name":str(native.name), "record":native}
	# 수호석 #147672: the wallet the guardian growth pays from.
	var wallet: String = ITEM_INVENTORY.coin_wallet(item_id)
	if not wallet.is_empty():
		var coin: Dictionary = _register(world, preload("res://scripts/loot/currency_drops.gd").wallet_record(wallet),lookup)
		return {"kind":"item", "name":wallet, "record":coin} if not coin.is_empty() else {}
	# Original item without a TWILIGHT owner yet: kept as a plain inventory item.
	var name: String = _box_name(world,item_id,lookup)
	var registered: Dictionary = _find_record(world,name,"",lookup)
	if not registered.is_empty():
		if RETIRED_ITEMS.record(registered): return {}
		# A TWILIGHT cash item that is exactly this 523 item (빛나는 장비 보호
		# 주문서 #166044, whose seal owner reads the 523 key): the box gives
		# the 523 item with the supplier's receipt (user decision 2026-12-08).
		if allow_native and EXACT_GRANT.item_class_id(world, name, registered, item_id) == item_id:
			var native_item: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % item_id)
			return {"kind":"exact_native", "name":str(native_item.name), "record":native_item}
		return {"kind":"item", "name":name, "record":registered}
	var usable: bool = not mastery_spec(item_id).is_empty()
	var record: Dictionary = _register(world, {"name":name, "grade":_grade(item_id, lookup), "type":"소모품" if usable else "재료", "slot":"consumable" if usable else "material", "stackable":true,
		"weight":_weight(item_id, lookup), "source_weight_origin":"current523_original_estimate", "droppable":false, "sellable":false, "source":ITEM_TAG, "source_item_class_id":item_id,
		"sourceId":"cash523:%d" % item_id, "desc":_leaf_desc(item_id)},lookup)
	return {"kind":"item", "name":name, "record":record} if not record.is_empty() else {}

static func _leaf_desc(item_id: int) -> String:
	var book: Dictionary = mastery_spec(item_id)
	if not book.is_empty(): return "원본523 무기 수련의 서 · 사용 시 해당 무기 숙련치 +%d" % int(book.points)
	return "원본523 아이템 · 현금 상점 상자 구성품 · TWILIGHT 사용 기능 연결 대기"

static func _walk(world, item_id: int, seen: Dictionary, depth: int, lookup: LOOKUP.CashInstallScope) -> void:
	if depth > MAX_DEPTH or seen.has(item_id) or RETIRED_ITEMS.item(item_id): return
	seen[item_id] = true
	_resolve(world,item_id,true,lookup)
	# A substituted row's own earlier record (stacks already held load).
	if BOX_REMOVED.KEPT_SUBSTITUTES.has(item_id): _resolve(world,item_id,false,lookup)
	var spec: Dictionary = definition(item_id)
	if spec.get("kind") == "gotcha": return
	for entry: Dictionary in spec.get("entries", []) + spec.get("removed_entries", []): _walk(world,int(entry.item_class_id),seen,depth+1,lookup)
	# A box emptied by the removal is no box, but the items a player may
	# already hold from it still need their catalog record.
	for removed: int in _emptied.get(item_id, []): _walk(world,removed,seen,depth+1,lookup)

## Registers every box/reward item reachable from listed offers (also needed
## after a reload so saved stacks keep their record) and returns shop bindings.
static func _install_products(catalog, id: int, include_bonuses: bool) -> PackedInt64Array:
	if catalog is RefCounted and catalog.get_script() == preload("res://scripts/shop/source523_shop_catalog.gd"):
		return catalog.install_item_products(id, include_bonuses)
	# Custom source/test adapters retain their precise full offer contract.
	var result := PackedInt64Array()
	var offer: Dictionary = catalog.market_offer(id)
	for link: Dictionary in offer.get("products", []) + (offer.get("bonuses", []) if include_bonuses else []):
		var product: Dictionary = link.product.definition
		if int(product.get("UnitID", 0)) == 4: result.append(int(product.ClassID))
	return result

static func install(world, catalog, counts: Dictionary = {}) -> Dictionary:
	var bindings: Dictionary = {}
	if not available() or catalog == null: return bindings
	var lookup: LOOKUP.CashInstallScope = _install_lookup(world,catalog,true)
	var seen: Dictionary = {}
	for key: String in CashMarket.data().entries:
		for item_id: int in _install_products(catalog, int(key), false):
			_walk(world,item_id,seen,0,lookup)
			# A box the removal emptied is not sold (its record stays registered
			# by _walk for boxes a player already holds).
			if removed_item(item_id): continue
			var target: Dictionary = _resolve(world,item_id,false,lookup)
			if target.get("kind") in ["box", "item"]: bindings["4:%d" % item_id] = {"name":str(target.name), "record":target.record.duplicate(true)}
	# The same original boxes sold for game currency (다이아, 명예 코인, 아데나,
	# 마일리지 …) in the displayed BM shop (user report 2026-11-21: 52 box
	# products, e.g. 발라카스의 전투 스톤 패키지, were refused). Only boxes are
	# bound here; their contents open through the same original rules.
	for purchase_id: int in displayed_purchases(catalog):
		if CashMarket.listed(purchase_id): continue
		for box_id: int in _install_products(catalog, purchase_id, true):
			if not is_package(box_id): continue
			if bindings.has("4:%d" % box_id): continue
			_walk(world,box_id,seen,0,lookup)
			var box: Dictionary = _resolve(world,box_id,false,lookup)
			if box.get("kind") == "box": bindings["4:%d" % box_id] = {"name":str(box.name), "record":box.record.duplicate(true)}
	# The boxes the removal emptied keep their box record, also those no
	# listed offer reaches (a box a player already holds still loads).
	for emptied: int in BOX_REMOVED.EMPTIED_BOXES:
		if not seen.has(emptied): _resolve(world,emptied,false,lookup)
	# An item that left the removal (cash_box_removed523 RETURNED) keeps the
	# "cash523:<id>" record it was issued under (an old save's stack loads;
	# reconcile_package_stock moves it to the original stack).
	for returned: int in BOX_REMOVED.RETURNED:
		if is_package(returned): _walk(world,returned,seen,0,lookup)
		else: _resolve(world,returned,false,lookup)
	if lookup is OfferLookup:
		counts["projected"] = lookup.projected
		counts["repeated"] = lookup.repeated
	if lookup != null: lookup.close()
	world._index_item_weights()
	return bindings

## Purchase IDs the original MarketDisplay lists, ascending.
static func displayed_purchases(catalog) -> Array[int]:
	var found: Dictionary = {}
	for row: Dictionary in catalog.rows("MarketDisplay"): found[int(row.get("PurchaseID", 0))] = true
	var ids: Array[int] = []
	for id: Variant in found.keys():
		if int(id) > 0: ids.append(int(id))
	ids.sort()
	return ids

static func current_class(world) -> int:
	return int(preload("res://scripts/loot/current523_native_stack.gd").current_class(world))

static func _eligible(entry: Dictionary, class_id: int, select: bool) -> bool:
	if select: return int(entry.class_id) == 0 or int(entry.class_id) == class_id
	return int(entry.limit_class) == ALL_CLASSES or int(entry.limit_class) == class_id

## LuckyBagEntityView.Probability is out of this many.
const WHOLE_CHANCE: int = 10000000

## The rewards one opening of a bag yields for the player's class. The random
## rows of 켄트 성의 전리품 add up to 5%: the rest gives only the fixed rows (user
## decision 2026-12-24, as box_original_chance523 for the boxes monsters drop).
## A box that only lacks removed rows still draws over the rows it has, and so
## does one without a fixed row (none is sold): its opening always gives.
static func roll_bag(spec: Dictionary, class_id: int, random: RandomNumberGenerator) -> Dictionary:
	var rewards: Array = []
	var weighted: Array = []
	var total: int = 0
	for entry: Dictionary in spec.entries:
		if not _eligible(entry, class_id, false): continue
		if (entry.given or int(entry.probability) > 0) and RETIRED_ITEMS.item(entry.item_class_id):
			return {"ok":false, "reason":RETIRED_ITEMS.REASON+" · 상자 보존"}
		if entry.given: rewards.append(entry)
		elif int(entry.probability) > 0:
			weighted.append(entry)
			total += int(entry.probability)
	if not weighted.is_empty() and not rewards.is_empty():
		var original: int = total
		for entry: Dictionary in spec.get("removed_entries", []):
			if not entry.given and _eligible(entry, class_id, false): original += int(entry.probability)
		if original < WHOLE_CHANCE: total = WHOLE_CHANCE
	if not weighted.is_empty():
		var pick: int = random.randi_range(1, total)
		for entry: Dictionary in weighted:
			pick -= int(entry.probability)
			if pick <= 0:
				rewards.append(entry)
				break
	if rewards.is_empty(): return {"ok":false, "reason":"현재 직업이 받을 수 있는 원본 구성품이 없습니다"}
	return {"ok":true, "rewards":rewards}

static func options(spec: Dictionary, class_id: int) -> Array:
	var result: Array = []
	if int(spec.root_class_id) != 0 and int(spec.root_class_id) != class_id: return result
	for entry: Dictionary in spec.entries:
		if _eligible(entry, class_id, true) and not RETIRED_ITEMS.item(entry.item_class_id): result.append(entry)
	return result

## Original weapon mastery book: MasteryWeaponPointAmount with the weapon
## type as BonusApplicationTargetID.
static func mastery_spec(item_id: int) -> Dictionary:
	var found: Array = []
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", "")) == "MasteryWeaponPointAmount": found.append(bonus)
	if found.size() != 1 or not integer(found[0].get("Value")) or int(found[0].Value) <= 0 or not integer(found[0].get("BonusApplicationTargetID")): return {}
	return {"points":int(found[0].Value), "weapon_type":int(found[0].BonusApplicationTargetID)}

static func _use_mastery(world, item_name: String, spec: Dictionary) -> String:
	var runtime = world.get("weapon_mastery")
	if runtime == null or not bool(runtime.enabled): return "무기 숙련 원본 팩을 확인할 수 없습니다 · 아이템 보존"
	var weapon: int = int(runtime.core.normalize_weapon(int(spec.weapon_type)))
	if weapon <= 0: return "원본 무기 종류를 숙련에 연결할 수 없습니다 · 아이템 보존"
	var plan: Dictionary = runtime.core.plan_points(runtime.state, weapon, str(int(spec.points)), runtime._receipt("cash_package_mastery_book"))
	if not plan.get("ok", false): return "%s · 아이템 보존" % runtime.reason_text(str(plan.get("reason", "")))
	var inventory: Dictionary = world.inventory.duplicate(true)
	var have: int = int(inventory.get(item_name, 0))
	if have < 1: return "아이템이 없습니다"
	if have == 1: inventory.erase(item_name)
	else: inventory[item_name] = have - 1
	var result: Dictionary = runtime._commit(plan, {"inventory":inventory})
	if not result.get("ok", false): return "%s · 아이템 보존" % runtime.reason_text(str(result.get("reason", "")))
	world.hud.refresh_inventory(world.inventory)
	return "%s 사용 · 무기 숙련치 +%d" % [item_name, int(spec.points)]

static func supports_bag_record(record: Dictionary) -> bool:
	var id: int=int(record.get("source_item_class_id",0))
	if record.get("source")==TAG:return is_package(id)
	return record.get("source")==ITEM_TAG and not mastery_spec(id).is_empty()

static func try_use(world, item_name: String) -> bool:
	var lookup_started: int = FRAME_HITCH.now()
	var record: Dictionary = world._find_catalog_item_record(item_name)
	FRAME_HITCH.detail("cash.lookup", lookup_started)
	if record.get("source") == ITEM_TAG:
		var book: Dictionary = mastery_spec(int(record.get("source_item_class_id", 0)))
		if book.is_empty(): return false
		world.hud.show_message(_use_mastery(world, item_name, book))
		return true
	if record.get("source") != TAG: return false
	var item_id: int = int(record.get("source_item_class_id", 0))
	var spec: Dictionary = definition(item_id)
	if spec.is_empty():
		# A box the removal emptied gives nothing: the original "can't use"
		# sentence; the box stays (and can be deleted from the bag).
		refuse(world, RETIRED_ITEMS.REASON if _emptied.has(item_id) else "원본523 상자 정의를 확인할 수 없습니다 · 아이템 보존")
		return true
	if int(world.inventory.get(item_name, 0)) < 1:
		refuse(world, "상자가 없습니다")
		return true
	var class_id: int = current_class(world)
	if spec.kind == "select":
		var choices: Array = options(spec, class_id)
		if choices.is_empty():
			refuse(world, "현재 직업이 고를 수 있는 원본 구성품이 없습니다 · 아이템 보존")
			return true
		_choose(world, item_name, choices)
		return true
	if spec.kind == "gotcha":
		var skill_draw: bool = false
		for entry: Dictionary in spec.entries:
			var spell_card: int = int(entry.get("spell_card_id",0))
			skill_draw = skill_draw or spell_card > 0
			if spell_card > 0 and not skill_draw_allows_class(SOURCE.row("BuffCard",spell_card),class_id):
				refuse(world, "현재 직업의 스킬 카드 뽑기팩을 사용하세요 · 아이템 보존")
				return true
		# One draw result at a time (the inventory ticket owner refuses the
		# same way): a pack used while the previous result is still open is
		# kept, and the refusal is shown over the open window instead of
		# being held like a grant line (2026-12-10: a second 스킬 카드 뽑기팩
		# stayed in the bag with no message). A card pack opened then used to
		# credit its cards with no result window at all.
		if world.hud.has_method("is_card_reveal_busy") and world.hud.is_card_reveal_busy():
			reveal_refusal(world, REVEAL_PENDING_SKILL if skill_draw else REVEAL_PENDING_CARD)
			return true
		var next_rng := RandomNumberGenerator.new()
		next_rng.state = rng.state
		var drawn: Dictionary = open(world, item_name, roll_gotcha_with_bonus(spec,next_rng))
		if drawn.get("ok",false): rng.state = next_rng.state
		notify(world, drawn)
		return true
	var next_rng := RandomNumberGenerator.new()
	next_rng.state = rng.state
	var roll_started: int = FRAME_HITCH.now()
	var rolled: Dictionary = roll_bag(spec, class_id, next_rng)
	FRAME_HITCH.detail("cash.roll", roll_started)
	if not rolled.ok:
		refuse(world, str(rolled.reason) + " · 아이템 보존")
		return true
	var result: Dictionary = open(world, item_name, rolled.rewards)
	if result.get("ok",false):rng.state=next_rng.state
	notify(world, result)
	return true

## The line of one opening: the grant line, or the refusal's reason.
static func notify(world, result: Dictionary) -> void:
	if result.get("ok", false): world.hud.show_message(str(result.get("message", "")))
	else: refuse(world, str(result.get("reason", "")) if not str(result.get("reason", "")).is_empty() else "상자를 열 수 없습니다 · 상자 보존")

## A box that does not open always says why. renewal_hud.show_message drops
## every line while the original 카드 뽑기 window is open (the grant line must
## not lie over the cards), which left a refused box with no message at all
## (2026-12-10 pack run: "the box stayed (no message)" after a card box). A
## refusal is not a grant line: it goes through the HUD's explicit system
## message with the local priority show_message uses (2) and the combat log.
static func refuse(world, text: String) -> void:
	var hud: Variant = world.get("hud")
	if hud == null: return
	if hud.has_method("original_gacha_reveal_open") and hud.original_gacha_reveal_open():
		if hud.has_method("show_reveal_refusal"): hud.show_reveal_refusal(text)
		elif hud.has_method("show_source_system_message"):
			hud.show_source_system_message(text, 2)
			if hud.has_method("append_log"): hud.append_log(text)
		else: hud.show_message(text)
	else: hud.show_message(text)

const REVEAL_PENDING_SKILL: String = "먼저 스킬 카드 결과를 확인하세요"
const REVEAL_PENDING_CARD: String = "카드 결과 연출 중 · 아이템 보존"

## A use refused because a card result is still open: logged and shown over
## the open window (hud.show_reveal_refusal).
static func reveal_refusal(world, text: String) -> void:
	if world.hud.has_method("show_reveal_refusal"): world.hud.show_reveal_refusal(text)
	else: world.hud.show_message(text)

## The original 선택 보상 window over this box's eligible rows
## (source523_cash_select); nothing is used until a row is confirmed.
static func _choose(world, item_name: String, choices: Array) -> Node:
	var previous: Node = world.get_node_or_null("Source523CashSelect")
	if previous != null:
		previous.name = "Source523CashSelectClosed"
		previous.queue_free()
	var owner: Node = load("res://scripts/shop/source523_cash_select.gd").new()
	owner.configure(world, item_name, choices)
	world.add_child(owner)
	owner.present()
	return owner

## Debits one box and delivers the given original rewards in one save.
static func open(world, item_name: String, rewards: Array) -> Dictionary:
	if busy: return {"ok":false, "reason":"상자 개봉 처리 중"}
	var phase: int = FRAME_HITCH.now()
	if RETIRED_ITEMS.retired_reference(item_name) or RETIRED_ITEMS.record(world._find_catalog_item_record(item_name)):
		return {"ok":false, "reason":RETIRED_ITEMS.REASON}
	for entry: Dictionary in rewards:
		if RETIRED_ITEMS.item(entry.get("item_class_id")):
			return {"ok":false, "reason":RETIRED_ITEMS.REASON+" · 상자 보존"}
	var catalog_size: int = world.catalog_db["아이템"].size()
	var item_db_size: int = world.item_db.size()
	var inventory: Dictionary = world.inventory.duplicate(true)
	var have: int = int(inventory.get(item_name, 0))
	if have < 1: return {"ok":false, "reason":"상자가 없습니다"}
	if have == 1: inventory.erase(item_name)
	else: inventory[item_name] = have - 1
	# Only new entries are added to this opening's bag below (tickets, stacks,
	# equipment); no existing entry is changed. A top-level copy keeps the
	# live bag untouched until the save passes without deep-copying every
	# entry of a big bag (cash.copy 40-90 ms on a ~600-entry save).
	var instances: Dictionary = world.item_instances.duplicate(false)
	var next_id: int = int(world.next_item_instance_id)
	phase = FRAME_HITCH.detail_next("cash.copy", phase)
	var cards_before: Dictionary = {}
	var card_results: Array = []
	var card_rewards: int = 0
	var card_categories: Dictionary = {}
	var skill_results: Array[Dictionary] = []
	var skill_cards: Array = []
	var received: Array[String] = []
	var acquisitions: Array[Dictionary] = []
	var failure: String = ""
	for entry: Dictionary in rewards:
		var item_id: int = int(entry.item_class_id)
		var amount: int = int(entry.amount)
		var spell_card: int = int(entry.get("spell_card_id",0))
		var target: Dictionary
		if spell_card > 0:
			if item_id != skill_book_for(spell_card) or not skill_draw_allows_class(SOURCE.row("BuffCard",spell_card),current_class(world)):
				failure = "스킬 뽑기 결과의 마법서 또는 직업을 확인할 수 없습니다"
				break
			var record: Dictionary = DROPS.variant_item(DROPS.definition_id(str(item_id)).get("native_record",{}),1)
			if NATIVE_STACK.profile(record).get("kind") != "skill_book":
				failure = "원본 스킬 카드의 스킬 정체를 확인할 수 없습니다"
				break
			# The drawn skill card joins the skill card deck as a card (as a 변신
			# card joins its collection); its book only names the skill it teaches.
			for unused: int in range(amount): skill_cards.append(spell_card)
			continue
		elif int(entry.get("card_id",0)) > 0:
			target = _card_target(world,int(entry.card_id))
		else:
			var shared: Dictionary = shared_inventory_package(world,item_id) if entry.get("bless",1) == 1 and entry.get("enchant",0) == 0 else {}
			target = {"kind":"native","name":shared.name,"record":shared} if not shared.is_empty() else resolve(world,item_id)
		if target.is_empty():
			# The drawn card's BuffCard row names no single catalog card (or the
			# item no owner): the id stays in the reason for the pack run.
			failure = "원본 카드 정의 연결 실패 (BuffCard %d)" % int(entry.card_id) if int(entry.get("card_id",0)) > 0 else "원본 카드 정의 연결 실패"
			break
		if item_id == ADVANCED_POWDER_ID and (target.kind != "native" or entry.get("bless", 1) != 1 or entry.get("enchant", 0) != 0):
			failure = "상급 축복의 가루 원본 지급 조건을 확인할 수 없습니다"
			break
		if item_id in ITEM_INVENTORY.SHARED_SHOP_MATERIAL_IDS and target.kind == "native" and (entry.get("bless", 1) != 1 or entry.get("enchant", 0) != 0):
			failure = "원본 제작 재료의 축복·강화 상태를 확인할 수 없습니다"
			break
		if target.kind == "card":
			card_rewards += 1
			card_categories[target.category] = true
			if cards_before.is_empty(): cards_before = world.card_draw_fusion.export_state()
			for unused: int in range(amount):
				var outcome: Dictionary = world.card_draw_fusion.receive_source_card(target.category, target.record, {"card_id":int(target.card_id),
					"item_class_id":item_id, "source_snapshot":"patch523", "origin":"twilight_cash_package", "box_item_class_id":int(definition_id_of(world, item_name))})
				if not outcome.get("ok", false):
					failure = str(outcome.get("error", "카드 지급 실패"))
					break
				for result: Variant in outcome.get("results", []):
					if entry.get("bonus", false) and result is Dictionary:
						result = (result as Dictionary).duplicate()
						result["bonus"] = true
					card_results.append(result)
			received.append("%s (%s)" % [str(target.record.name), target.category])
		elif target.kind == "mastery_ticket":
			var ticket_name: String = str(target.name)
			if amount > 1000: failure = "한 번에 받을 티켓이 너무 많습니다"
			else:
				inventory[ticket_name] = int(inventory.get(ticket_name, 0)) + amount
				for unused: int in range(amount):
					var uid: String = Crypto.new().generate_random_bytes(16).hex_encode()
					while instances.has(uid): uid = Crypto.new().generate_random_bytes(16).hex_encode()
					instances[uid] = {"name":ticket_name, "record":target.record.duplicate(true), "level":0, "element":"", "element_level":0, "bless_state":"normal"}
				received.append("%s ×%d" % [ticket_name, amount])
		elif target.kind in ["native_equipment","symbol_material","period_supply","exact_native"]:
			if target.kind == "symbol_material" and (entry.get("bless",1) != 1 or entry.get("enchant",0) != 0):
				failure = "원본 성수의 축복·강화 상태를 확인할 수 없습니다"
				break
			var view := NATIVE_STACK.SupplierView.new()
			view.host=world; view.inventory=inventory; view.item_instances=instances; view.gold=world.gold
			var bless: Variant = entry.get("bless",1) if target.kind in ["period_supply","exact_native"] else 1
			var enchant: Variant = entry.get("enchant",0) if target.kind in ["period_supply","exact_native"] else 0
			var issued: Dictionary = ITEM_INVENTORY.stage(view, [{"item_class_id":item_id, "amount":amount, "bless_raw":bless, "enchant":enchant}], {"kind":"twilight_cash_package", "box_item_class_id":definition_id_of(world, item_name), "item_class_id":item_id}, true)
			view.free()
			if not issued.get("ok", false): failure = str(issued.get("error", "원본 장비 지급 실패"))
			else:
				inventory = issued.overrides.inventory
				instances = issued.overrides.item_instances
				acquisitions.append(issued.acquired_classes)
				received.append("%s ×%d" % [str(target.name), amount])
		elif target.kind == "native":
			var native_name: String = str(target.name)
			if int(inventory.get(native_name, 0)) > LIMIT - amount:
				failure = "아이템 보유 범위 초과"
			else:
				# `instances` is this opening's own detached copy: add the new
				# stack to it rather than deep-copying the whole bag per reward.
				var staged: Dictionary = NATIVE_STACK.stage_grant(target.record, amount, instances, {"kind":"twilight_cash_package", "box_item_class_id":definition_id_of(world, item_name), "item_class_id":item_id}, true)
				if not staged.get("ok", false): failure = str(staged.get("error", "원본 물리 지급 실패"))
				else:
					instances = staged.item_instances
					inventory[native_name] = int(inventory.get(native_name, 0)) + amount
					var received_class: int = int(target.record.get("source_item_class_id",item_id))
					acquisitions.append({native_name:{received_class:true}})
					var label: String = ITEM_LABEL.display_name(target.record, native_name)
					received.append("%s ×%d" % [label, amount])
		else:
			var name: String = str(target.name)
			if int(inventory.get(name, 0)) > LIMIT - amount:
				failure = "아이템 보유 범위 초과"
			else:
				inventory[name] = int(inventory.get(name, 0)) + amount
				var record: Dictionary = target.record
				if not str(world._enhancement_kind_for_record(record)).is_empty():
					if amount > 1000: failure = "한 번에 받을 장비가 너무 많습니다"
					for unused: int in range(mini(amount, 1000)):
						while instances.has(str(next_id)): next_id += 1
						instances[str(next_id)] = {"name":name, "level":maxi(0, int(entry.get("enchant", 0))), "element":"", "element_level":0, "record":record.duplicate(true), "sourceId":str(record.get("sourceId", ""))}
						next_id += 1
				received.append("%s ×%d" % [name, amount])
		if not failure.is_empty(): break
	var cards_after: Dictionary = {}
	if not cards_before.is_empty():
		cards_after = world.card_draw_fusion.export_state()
		world.card_draw_fusion.import_state(cards_before)
	if not failure.is_empty(): return {"ok":false, "reason":failure + " · 상자 보존"}
	phase = FRAME_HITCH.detail_next("cash.rewards", phase)
	if world.has_method("_index_item_weights_appended"): world._index_item_weights_appended(catalog_size, item_db_size)
	else: world._index_item_weights()
	var overweight: String = world.carried_weight.box_refusal(inventory, world.item_weight_index, world._carrying_capacity(), 1)
	if not overweight.is_empty(): return {"ok":false, "reason":overweight}
	phase = FRAME_HITCH.detail_next("cash.weights", phase)
	# The full save validation checks this payload now; the file is written by
	# the general save in the next frame (background writer on the phone,
	# #719). Box debit and rewards land in the same save, so a crash before it
	# keeps the box and loses the rewards together (never duplicated).
	var staged: Dictionary = {"inventory":inventory, "item_instances":instances, "next_item_instance_id":next_id}
	if not cards_after.is_empty(): staged["card_draw_fusion"] = cards_after
	var skill_stage: Dictionary = {}
	if not skill_cards.is_empty():
		skill_stage = world.skill_cards523.stage_cards(skill_cards)
		if not skill_stage.get("ok", false): return {"ok":false, "reason":str(skill_stage.get("reason","스킬 카드 지급 실패")) + " · 상자 보존"}
		if skill_stage.has("original_skill_state"): staged["original_skill_state"] = skill_stage.original_skill_state
		for result: Dictionary in skill_stage.results:
			skill_results.append(result)
			received.append(str(result.name))
	var skill_draw: bool = not skill_results.is_empty() and rewards.all(func(entry: Dictionary) -> bool: return int(entry.get("spell_card_id",0)) > 0)
	# Skill draws follow the ticket path: persist the exact cards before reveal.
	var batched: bool = skill_cards.is_empty() and card_results.is_empty() and world.has_method("_request_general_save")
	busy = true
	var checked: Error
	if batched:
		checked = world._save_game(true, staged, {}, true)
	elif world.has_method("_save_game_durable"):
		checked = world._save_game_durable(true, staged)
	else:
		checked = world._save_game(true, staged)
	busy = false
	phase = FRAME_HITCH.detail_next("cash.save", phase)
	if checked != OK:
		if not skill_stage.is_empty(): world.skill_cards523.rollback_cards(skill_stage)
		return {"ok":false, "reason":"상자 개봉 저장 실패 · 상자와 기존 보유 상태 보존"}
	if not skill_stage.is_empty(): world.skill_cards523.finish_cards(skill_stage)
	world.inventory = inventory
	world.item_instances = instances
	world.next_item_instance_id = next_id
	if not cards_after.is_empty(): world.card_draw_fusion.import_state(cards_after)
	if batched: _request_save(world)
	if world.has_method("_invalidate_equipment_static"): world._invalidate_equipment_static()
	for acquisition: Dictionary in acquisitions:
		ITEM_INVENTORY.note_committed_acquisitions(world,acquisition)
	_publish(world, not card_results.is_empty(), not skill_results.is_empty())
	phase = FRAME_HITCH.detail_next("cash.adopt", phase)
	var message: String = "%s 개봉 · %s" % [item_name, ", ".join(received)]
	if world.hud.has_method("append_log"): world.hud.append_log(message)
	# The card draw screen is only for a box whose every reward is a card (a
	# card box / draw pack). A box that also gives other goods (e.g. 나르엔의
	# 찬란한 보급 상자: equipment box, skill pack box and two card items)
	# keeps the normal box result line; its cards are still credited (user
	# report 2026-12-02 "일부 상자류 오픈 시 카드 뽑기가 나옴").
	if not card_results.is_empty() and card_categories.size() == 1 and card_rewards == rewards.size() and world.hud.has_method("present_card_reveal"):
		var box_title: String = label(definition_id_of(world, item_name))
		world.hud.present_card_reveal(str(card_categories.keys()[0]), {"ok":true, "results":card_results, "title":box_title if not box_title.is_empty() else item_name}, false)
		FRAME_HITCH.detail("cash.reveal", phase)
	elif skill_draw and world.hud.has_method("present_skill_card_draw"):
		var box_title: String=label(definition_id_of(world,item_name))
		world.hud.present_skill_card_draw(skill_results,box_title if not box_title.is_empty() else item_name)
	return {"ok":true, "message":message, "received":received}

## The opened box's save: the next frame's general save (one per frame).
static func _request_save(world) -> void:
	if not world.is_inside_tree() or not world.has_method("_request_general_save"):
		world._save_game(true)
		return
	var tree: SceneTree = world.get_tree()
	var request: Callable = Callable(world, "_request_general_save")
	if not tree.process_frame.is_connected(request): tree.process_frame.connect(request, CONNECT_ONE_SHOT)

## Items only: the bag and quickslot counts and the carried weight, next
## frame (as a pickup). Cards change the character sheet (collections,
## stats): the full publish then runs one frame later, after the reveal
## has been built.
static func _publish(world, cards: bool, skills: bool = false) -> void:
	if not world.has_method("_queue_inventory_hud_refresh") or not world.is_inside_tree():
		world.hud.refresh_inventory(world.inventory)
		if not cards and not skills and world.has_method("publish_bag_change_hud"): world.publish_bag_change_hud("source523_cash_packages._publish")
		elif world.has_method("_update_hud"): world._update_hud("source523_cash_packages._publish")
		return
	world._queue_inventory_hud_refresh()
	if not cards: return
	if world.get("card_collections") != null: world.card_collections.invalidate()
	var full: Callable = Callable(world, "_update_hud").bind("source523_cash_packages._publish")
	var tree: SceneTree = world.get_tree()
	if not tree.process_frame.is_connected(full): tree.process_frame.connect(full, CONNECT_ONE_SHOT)

static func definition_id_of(world, item_name: String) -> int:
	return int(world._find_catalog_item_record(item_name).get("source_item_class_id", 0))

static func _weight_of(world, inventory: Dictionary) -> int:
	return world.carried_weight.points(world.carried_weight.total(inventory,world.item_weight_index))

## The base World and Main.tscn presentation adapter have the same audited
## lookup/install path. Only these exact synchronous owners use append-only
## install path with their default quest/mastery/template owners. Custom owners
## and fixtures keep public lookup; injected source data is still validated.
static func _install_lookup(world, catalog, offers: bool = false) -> LOOKUP.CashInstallScope:
	if not world is Node or world.get_script() == null or world.get_script().resource_path not in ["res://scripts/world.gd","res://scripts/potion_feedback_world.gd"]: return null
	if not catalog is RefCounted or catalog.get_script() == null or catalog.get_script().resource_path != "res://scripts/shop/source523_shop_catalog.gd": return null
	if world.quest_auto != null and (not world.quest_auto is Object or world.quest_auto.get_script() == null or world.quest_auto.get_script().resource_path != "res://scripts/quests/quest_auto_runner.gd"): return null
	if world.weapon_mastery != null:
		if not _default_owner(world.weapon_mastery,"res://scripts/mastery/mastery_runtime.gd"): return null
		if not _default_owner(world.weapon_mastery.reset_ticket,"res://scripts/mastery/mastery_reset_ticket.gd"): return null
	var store: Object = preload("res://scripts/loot/current523_native_fields.gd")._store
	if store != null and store.get_script() != DROPS.CURRENT_DTO.TemplateStore: return null
	if is_same(world.catalog_db.get("아이템",[]),world.item_db): return null
	var sources: Array = [world.catalog_db.get("아이템",[]),world.item_db]
	if offers and is_same(catalog._shared.get("ItemClass"), true):
		return OfferLookup.new(sources)
	return LOOKUP.CashInstallScope.new(sources)

static func _find_record(world, name: String, source_id: String, lookup: LOOKUP.CashInstallScope) -> Dictionary:
	if lookup != null: return world._find_catalog_item_record_cash_install(name,source_id,lookup)
	return world._find_catalog_item_record(name) if source_id.is_empty() else world._find_catalog_item_record(name,source_id)

static func _default_owner(value: Variant, path: String) -> bool:
	return value is Object and value.get_script() != null and value.get_script().resource_path == path
