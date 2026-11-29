extends RefCounted
## TWILIGHT 근사 — 사용자 결정 2026-11-29: 원본 523에서 배울 수 없던 직업 스킬
## (원본 판매처가 혈맹 상인이라 혈맹 레벨이 필요한 31건, 원본 스킬서가 드랍·이벤트
## 전용이라 입수처가 없는 30건 = 직업·스킬 61행, 스킬 카드 덱 41의 카드 59장)을
## 스킬 카드 뽑기와 스킬 카드 합성에서 얻는다.
##
## 뽑기: 원본 직업 스킬 카드 뽑기 풀(뽑기팩·뽑기권·하프팩, GotChaEntityView 덱 41 전용 풀)에
##   같은 등급 칸으로 넣는다. 원본 풀에 있는 등급(일반·영웅)만 넣고, 풀의 직업(풀의 모든
##   원본 카드를 배울 수 있는 직업)이 SpellLearnLimit로 배울 수 있는 카드만 넣는다.
##   가중치: 새 카드는 그 등급 원본 항목의 최소 단위(1배) 가중치를 받고, 그 등급의 원본
##   합계가 그대로 남도록 등급 안에서 비례 재분배한다(정수, 최대 나머지). 등급별 확률과
##   풀 합계(1,000,000)는 원본 그대로다. 원본 저장의 뽑기권 정책 해시는 바꾸지 않는다
##   (원본 풀 문서는 그대로 두고, 추첨 후보를 만들 때만 더한다).
## 합성: 덱 41 합성 결과 후보에 같은 등급으로 넣는다(원본 IsMergeOut/IsNoMergeOut 대신).
##   결과는 기존처럼 목표 등급 후보 중 균등, 현재 직업이 배울 수 있는 카드만.
## 얻은 스킬서는 기존 원본 스킬서 학습 경로로 배운다(원본 직업·레벨 조건 그대로).
## 혈맹 레벨은 원본 혈맹 상인 판매 조건이라 이 경로에서는 요구하지 않는다.
## 원본 523에 전설·신화 등급 직업 스킬 뽑기 풀은 없어(합성 실패 마일리지 풀 901/912만
## 있고 진열되지 않음) 전설·신화 카드는 합성으로 얻는다. 일반 등급은 원본 합성 결과
## 등급이 아니라 뽑기로 얻는다.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const APPROXIMATION: String = "TWILIGHT_SKILL_CARD_EXTRA_POOL_20261129"
const DECK: int = 41
const CLAN: String = "clan_merchant"
const NO_SOURCE: String = "drop_event_only"
## BuffCard ID (덱 41) -> 원본에서 막힌 이유.
const CARDS: Dictionary = {
	# 원본 판매처가 혈맹 상인(혈맹 레벨 필요)
	15261:CLAN, 15321:CLAN, 18504:CLAN, 22353:CLAN, 19171:CLAN, 17571:CLAN, 15621:CLAN,
	15641:CLAN, 14901:CLAN, 14881:CLAN, 20411:CLAN, 16381:CLAN, 19791:CLAN, 19561:CLAN,
	19461:CLAN, 14911:CLAN, 14951:CLAN, 14591:CLAN, 15671:CLAN, 17011:CLAN, 16991:CLAN,
	15751:CLAN, 24824:CLAN, 24704:CLAN, 14511:CLAN, 16611:CLAN, 18841:CLAN, 19033:CLAN,
	15411:CLAN,
	# 원본 책이 드랍·이벤트 전용(입수처 없음)
	15291:NO_SOURCE, 15271:NO_SOURCE, 19862:NO_SOURCE, 15101:NO_SOURCE, 15311:NO_SOURCE,
	18324:NO_SOURCE, 22343:NO_SOURCE, 17591:NO_SOURCE, 15611:NO_SOURCE, 16461:NO_SOURCE,
	16411:NO_SOURCE, 19521:NO_SOURCE, 19731:NO_SOURCE, 23072:NO_SOURCE, 23192:NO_SOURCE,
	22952:NO_SOURCE, 14651:NO_SOURCE, 20401:NO_SOURCE, 18898:NO_SOURCE, 17621:NO_SOURCE,
	16191:NO_SOURCE, 16111:NO_SOURCE, 15831:NO_SOURCE, 14541:NO_SOURCE, 16591:NO_SOURCE,
	17892:NO_SOURCE, 17984:NO_SOURCE, 16691:NO_SOURCE, 15451:NO_SOURCE, 21988:NO_SOURCE,
}
static var _pool_cache: Dictionary = {}
static var _pool_generation: int = -1

static func has_card(card_id: int) -> bool:
	return CARDS.has(card_id)

static func _classes(card: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for limit: Dictionary in SOURCE.related("SpellLearnLimit", "SpellClassID", int(card.get("SpellClassID", 0))):
		if limit.get("IsTutorialSpell") == false: found[int(limit.get("ClassID", 0))] = true
	return found

static func _admitted(card: Dictionary) -> bool:
	return int(card.get("BuffCardDeckID", 0)) == DECK and int(card.get("StartDateTimeID", 0)) == 0 and int(card.get("EndDateTimeID", 0)) == 0

## The added rows of one original whole pool: `rows` = [{card_id, weight, grade_id}]
## in original order. Returns {} when nothing is added (not a pure deck-41 class pool),
## else {"weights": [new weight per original row], "added": [{card_id, weight, grade_id}]}.
static func pool_plan(pool_id: int, rows: Array) -> Dictionary:
	if _pool_generation != SOURCE.cache_generation():
		_pool_cache.clear()
		_pool_generation = SOURCE.cache_generation()
	var key: String = "%d|%d" % [pool_id, hash(rows)]
	if _pool_cache.has(key): return _pool_cache[key]
	var plan: Dictionary = _build_plan(rows)
	_pool_cache[key] = plan
	return plan

static func _build_plan(rows: Array) -> Dictionary:
	if rows.is_empty(): return {}
	var owners: Dictionary = {}
	var first: bool = true
	var present: Dictionary = {}
	var grade_total: Dictionary = {}
	for row: Dictionary in rows:
		var card: Dictionary = SOURCE.row("BuffCard", int(row.card_id))
		if int(card.get("BuffCardDeckID", 0)) != DECK: return {}
		present[int(row.card_id)] = true
		var weight: int = int(row.weight)
		if weight <= 0: continue
		var grade: int = int(row.grade_id)
		grade_total[grade] = int(grade_total.get(grade, 0)) + weight
		var classes: Dictionary = _classes(card)
		if first:
			owners = classes
			first = false
		else:
			for class_id: Variant in owners.keys():
				if not classes.has(class_id): owners.erase(class_id)
	if owners.is_empty(): return {}
	var added_by_grade: Dictionary = {}
	var ids: Array = CARDS.keys()
	ids.sort()
	for card_id: int in ids:
		if present.has(card_id): continue
		var card: Dictionary = SOURCE.row("BuffCard", card_id)
		if not _admitted(card) or not grade_total.has(int(card.GradeID)): continue
		var classes: Dictionary = _classes(card)
		var learnable: bool = true
		for class_id: Variant in owners:
			if not classes.has(class_id): learnable = false
		if not learnable: continue
		if not added_by_grade.has(int(card.GradeID)): added_by_grade[int(card.GradeID)] = []
		added_by_grade[int(card.GradeID)].append(card_id)
	if added_by_grade.is_empty(): return {}
	return redistribute(rows, added_by_grade)

## Pure weight rule (also checked without the 523 tables): `rows` =
## [{card_id, weight, grade_id}], `added_by_grade` = {grade_id: [card_id...]}.
## Each new card gets the grade's minimum original weight (one unit); the
## grade is scaled back to its original total (integer, largest remainder,
## original order first), so grade totals and the pool total stay original.
static func redistribute(rows: Array, added_by_grade: Dictionary) -> Dictionary:
	var grade_total: Dictionary = {}
	var grade_unit: Dictionary = {}
	for row: Dictionary in rows:
		var weight: int = int(row.weight)
		if weight <= 0: continue
		var grade: int = int(row.grade_id)
		grade_total[grade] = int(grade_total.get(grade, 0)) + weight
		grade_unit[grade] = mini(int(grade_unit.get(grade, weight)), weight)
	var weights: Array = []
	for row: Dictionary in rows: weights.append(int(row.weight))
	var added: Array = []
	var grades: Array = added_by_grade.keys()
	grades.sort()
	for grade: int in grades:
		if not grade_total.has(grade) or (added_by_grade[grade] as Array).is_empty(): continue
		var total: int = int(grade_total[grade])
		var unit: int = int(grade_unit[grade])
		var slots: Array = []
		for index: int in rows.size():
			if int(rows[index].grade_id) == grade and int(rows[index].weight) > 0: slots.append({"raw":int(rows[index].weight), "row":index})
		for card_id: Variant in added_by_grade[grade]: slots.append({"raw":unit, "card_id":int(card_id)})
		if total < slots.size(): continue
		var raw_total: int = total + unit * (added_by_grade[grade] as Array).size()
		var given: int = 0
		for slot: Dictionary in slots:
			var scaled: int = int(slot.raw) * total
			slot["value"] = maxi(1, scaled / raw_total)
			slot["rest"] = scaled % raw_total
			given += int(slot.value)
		var order: Array = range(slots.size())
		order.sort_custom(func(a: int, b: int) -> bool: return int(slots[a].rest) > int(slots[b].rest) or (int(slots[a].rest) == int(slots[b].rest) and a < b))
		var cursor: int = 0
		while given < total:
			var up: int = order[cursor % order.size()]
			slots[up].value = int(slots[up].value) + 1
			given += 1; cursor += 1
		cursor = 0
		while given > total:
			var down: int = order[order.size() - 1 - (cursor % order.size())]
			if int(slots[down].value) > 1:
				slots[down].value = int(slots[down].value) - 1
				given -= 1
			cursor += 1
		for slot: Dictionary in slots:
			if slot.has("row"): weights[int(slot.row)] = int(slot.value)
			else: added.append({"card_id":int(slot.card_id), "weight":int(slot.value), "grade_id":grade, "approximation":APPROXIMATION})
	if added.is_empty(): return {}
	return {"weights":weights, "added":added}

## Ticket-model rows ({card_id, weight, grade_id}) of `pool_id` with the extra
## cards: a new array (the original document rows are not changed).
static func ticket_entries(pool_id: int, entries: Array) -> Array:
	var plan: Dictionary = pool_plan(pool_id, entries)
	if plan.is_empty(): return entries
	var result: Array = []
	for index: int in entries.size():
		var copy: Dictionary = (entries[index] as Dictionary).duplicate()
		copy["weight"] = int(plan.weights[index])
		result.append(copy)
	for row: Dictionary in plan.added: result.append(row.duplicate())
	return result
