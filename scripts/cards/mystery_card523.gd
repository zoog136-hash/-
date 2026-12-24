extends RefCounted
## 미스터리 카드 (ItemCategory ScrollBuffCardRetry with BuffDeckID + GradeID).
## Its own text: "사용 시, 영웅 합성을 통해 전설 변신 카드 획득에 도전할 수 있다.
## 실패 시 영웅 변신 카드 1종 획득". One card is one fusion of that grade without
## material:
## - chance: BuffCardRuleMergeView.MysterySuccessProbability of the deck and
##   grade, out of 1,000,000 as its SuccessProbability (희귀 1%, 영웅 1%, 전설 2%);
## - a success gives a card of SuccessGradeID, a failure one of the item's grade;
## - both out of the cards a fusion gives (card_fusion523 fusion_pools), evenly.
## The rows name no fail points for it, so none are added.
## A file of its own: startup bakes on the phone hash current523_native_stack.gd,
## whose use_mystery_card gave the item's own grade every time.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE = STACK.SOURCE
const WHOLE: int = 1000000
const GRADE_NAMES: Dictionary = {1:"일반", 2:"고급", 3:"희귀", 4:"영웅", 5:"전설", 32:"신화", 52:"유일"}

## {"chance", "success", "failure"} of a deck and grade; {} without its row.
static func odds(deck_id: int, grade_id: int) -> Dictionary:
	for row: Dictionary in SOURCE.rows("BuffCardRuleMergeView"):
		if int(row.BuffCardDeckID) != deck_id or int(row.GradeID) != grade_id: continue
		if not GRADE_NAMES.has(int(row.SuccessGradeID)) or not GRADE_NAMES.has(grade_id): return {}
		return {"chance":int(row.MysterySuccessProbability), "success":GRADE_NAMES[int(row.SuccessGradeID)], "failure":GRADE_NAMES[grade_id]}
	return {}

## The item's bag text with its chance; `details` itself for every other item.
## patch523_monster_drops item_details (a startup bake input on the phone) knows
## no use for these cards and says so, which is no longer true.
static func described(details: String, record: Dictionary) -> String:
	var rule: Dictionary = STACK.mystery_card_rule(record) if record.get("source_m_native_item") == true else {}
	var chances: Dictionary = odds(rule.deck_id, rule.grade_id) if not rule.is_empty() else {}
	if chances.is_empty(): return details
	var lines: Array = Array(details.split("\n")).filter(func(line: String) -> bool: return not line.begins_with("원본 사용 조건·효과 미지원") and not line.begins_with("일부 발동·특수 효과 미적용"))
	lines.append("%s 카드 획득 확률 %s%% · 실패 시 %s 카드 1종 획득" % [chances.success, ("%.2f" % (chances.chance * 100.0 / WHOLE)).rstrip("0").rstrip("."), chances.failure])
	return "\n".join(lines)

## The fusion results of `grade` that this world can give.
static func pool(world: Node, category: String, grade: String) -> Array:
	return world.card_draw_fusion.fusion_pool(category, grade).filter(func(entry: Dictionary) -> bool:
		var id: int = int(entry.record.get("source_card_id", 0))
		var card: Dictionary = SOURCE.row("BuffCard", id)
		return not card.is_empty() and STACK.SERVER.allows(world, card.get("ServerLimitSetID", 0), 0, id).ok and not STACK.card_binding(world, category, id).is_empty())

## One use: {"won", "grade", "entry"}.
static func draw(success: Array, failure: Array, chances: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var won: bool = rng.randi_range(0, WHOLE - 1) < int(chances.chance)
	var cards: Array = success if won else failure
	return {"won":won, "grade":chances.success if won else chances.failure, "entry":cards[rng.randi_range(0, cards.size() - 1)]}

## {} for every other item; the shared stack owner takes it then.
static func try_use(world: Node, item_name: String, selected: String = "") -> Dictionary:
	var named: Dictionary = world._find_catalog_item_record(item_name)
	var held: Variant = world.item_instances.get(selected, {}) if not selected.is_empty() else {}
	var record: Dictionary = held.record if held is Dictionary and held.get("name") == item_name and held.get("record") is Dictionary else named
	var rule: Dictionary = STACK.mystery_card_rule(record)
	if rule.is_empty() or STACK.RETIRED_ITEMS.record(record) or STACK.RETIRED_ITEMS.retired_reference(item_name): return {}
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty(): return STACK._failure("원본 소비 저장 보호 중 · 물리 수량 보존")
	if not world._patch523_item_allowed() or world.hp <= 0 or world._option_awakening_busy(): return STACK._failure("현재 사용·생존 상태 조건 미충족")
	var uid: String = ""
	var owned: Dictionary = {}
	var total: int = 0
	for id: String in world.item_instances:
		var entry: Variant = world.item_instances[id]
		if not entry is Dictionary or entry.get("name") != item_name or not entry.has(STACK.RECEIPT): continue
		var current: Dictionary = STACK.proof(world, id)
		if current.is_empty(): return STACK._failure("원본 물리 소유·최초량·잔량 증명 불일치")
		total += int(current.remaining)
		if uid.is_empty() and (selected.is_empty() or selected == id) and not world._item_locked(item_name, id):
			uid = id
			owned = current
	if uid.is_empty() and selected.is_empty():
		var adopted: Dictionary = STACK.adopt_plain_balance(world, item_name, named)
		if adopted.get("ok", false):
			uid = str(adopted.id)
			owned = STACK.proof(world, uid)
			total = int(owned.get("remaining", 0))
	if owned.is_empty() or total > int(world.inventory.get(item_name, 0)) or world._item_locked(item_name): return STACK._failure("선택 물리 개체·잠금·소지 수량 확인 필요 · 이름만 같은 보유품 보존")
	return _use(world, uid, owned, STACK.mystery_card_rule(owned.record))

static func _use(world: Node, uid: String, owned: Dictionary, rule: Dictionary) -> Dictionary:
	var chances: Dictionary = odds(rule.deck_id, rule.grade_id) if not rule.is_empty() else {}
	var success: Array = pool(world, str(rule.card_kind), chances.success) if not chances.is_empty() else []
	var failure: Array = pool(world, str(rule.card_kind), chances.failure) if not chances.is_empty() else []
	if success.is_empty() or failure.is_empty(): return STACK._failure("이 등급의 원본 카드가 없어 사용할 수 없습니다 · 아이템 보존")
	var rng := RandomNumberGenerator.new()
	rng.seed = world.rng.seed
	rng.state = world.rng.state
	var drawn: Dictionary = draw(success, failure, chances, rng)
	var card: Dictionary = SOURCE.row("BuffCard", int(drawn.entry.record.source_card_id))
	var item: Dictionary = STACK.D.item_definition(owned.record).get("original_item", {})
	var spec: Dictionary = {"kind":"fixed_card", "activation_status":"unrestricted", "card_kind":rule.card_kind, "card_id":int(card.ID), "deck_id":rule.deck_id, "original_card":card,
		"original_deck":SOURCE.row("BuffCardDeck", int(rule.deck_id)), "buff_card_cannot_swap":false, "server_limit_set_id":0,
		"item_requirements":{"targetting_type_id":item.get("TargettingTypeID"), "service_region_code":item.get("ServiceRegionCode", ""), "can_use_when_invisible":true}}
	var result: Dictionary = STACK.use_fixed_card(world, uid, owned, owned.record, spec, false, true)
	if result.get("ok", false):
		world.rng.seed = rng.seed
		world.rng.state = rng.state
		result.message = ("%s 합성 성공 · %s 획득" if drawn.won else "%s 합성 실패 · %s 획득") % [chances.success, str(drawn.entry.record.name)]
	return result
