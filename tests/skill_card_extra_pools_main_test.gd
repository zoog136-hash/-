extends SceneTree
## 사용자 결정 2026-11-29 (TWILIGHT 근사, scripts/cards/skill_card_extra523.gd):
## 원본에서 배울 수 없던 직업 스킬 61행(혈맹 상인 판매 31 · 드랍·이벤트 전용 30)을
## 스킬 카드 뽑기(원본 직업 풀에 있는 일반·영웅 등급)와 스킬 카드 합성(영웅·전설·신화
## 결과)에서 같은 등급으로 얻고, 받은 원본 스킬서를 원본 직업 조건으로 배운다.
## - 523 표 없이: 61행 목록과 가중치 규칙(등급 합계·풀 합계 보존), 연결 위치.
## - 523 표가 있으면: 실제 Main 13개 직업 전수 — 직업 뽑기 풀(뽑기권·뽑기팩의 실제 추첨
##   후보) / 합성 결과 후보 / 받는 스킬서의 원본 정체·직업 조건·학습 가능.
## - --runtime: 실제 UI 표본 — 테스트 아이템 지급 → 가방 터치로 뽑기팩 반복 사용 →
##   대상 스킬 카드가 덱에 들어와 습득(2026-11-30: 스킬서가 아니라 카드) → 퀵슬롯 등록 →
##   퀵슬롯 터치 시전, 스킬 카드 창 합성(재료 = 가방 터치로 등록한 중복 카드).
## user:// 는 끝에 원래대로 되돌린다.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const EXTRA = preload("res://scripts/cards/skill_card_extra523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const NF = preload("res://scripts/loot/current523_native_fields.gd")
const BOOK = preload("res://scripts/loot/patch523_skill_book.gd")
const RULES = preload("res://scripts/skill_rules.gd")
const LABELS = preload("res://scripts/ui/source523_item_identity.gd")
const BOX = preload("res://scripts/ui/original_ui/source_main_box_probability_window.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const MONSTER = preload("res://scenes/Monster.tscn")
const SKILL_WINDOW = preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
## [직업, 원본 BuffCard(덱 41), 이 게임의 스킬 ID] — 원본 판매처 혈맹 상인 31행 + 입수처 없음 30행.
const ROWS: Array = [
	["광전사",15261,"lmref_934db6cc84f27217"],
	["광전사",15291,"lmref_3a521395f8b1ed96"],
	["광전사",15271,"lmref_91b13894b856f9ee"],
	["광전사",19862,"lmref_3165fd34e9bcac3a"],
	["광전사",15321,"lmref_6efc29948b6d1fb9"],
	["광전사",15101,"lmref_60e149ee8774c1ca"],
	["광전사",15311,"lmref_77f1a7f1516d1d08"],
	["사신",18504,"lmref_56ced1af9b1191d8"],
	["사신",22353,"lmref_e7daaee0ed794006"],
	["사신",18324,"lmref_1d41aee732339e56"],
	["사신",22343,"lmref_802e3f13427ca5be"],
	["기사",19171,"lmref_49d19e5aa8b83e21"],
	["기사",17571,"lmref_63985e6f425023b4"],
	["기사",15621,"lmref_fd300f7febeeac14"],
	["기사",15641,"lmref_9930bf269660edf4"],
	["기사",17591,"lmref_09e25ba62bccd414"],
	["기사",15611,"lmref_e4a1c71950a0e431"],
	["요정",14901,"lmref_b772920cd4bea19f"],
	["요정",14881,"lmref_531b89e46aafd18c"],
	["요정",16461,"lmref_ef01381b531dbca0"],
	["요정",20411,"lmref_d0392cc00ecf6f83"],
	["요정",16381,"lmref_e872a8f286bd3913"],
	["요정",16411,"lmref_522b3f97aa2cdcb0"],
	["뇌신",19791,"lmref_f1dfcbb10ee881fa"],
	["뇌신",19561,"lmref_7411afb45d88ce38"],
	["뇌신",19461,"lmref_f7afaf54afcbb439"],
	["뇌신",19521,"lmref_7960b239328179c9"],
	["뇌신",19731,"lmref_b50a6d3e9d8942d6"],
	["마검사",23072,"lmref_117c88d8827a0a64"],
	["마검사",23192,"lmref_12391afd05611c98"],
	["마검사",22952,"lmref_8a3b534218ff7cbf"],
	["마법사",14881,"lmref_531b89e46aafd18c"],
	["마법사",14901,"lmref_b772920cd4bea19f"],
	["마법사",14911,"lmref_c748fb273d902d65"],
	["마법사",14951,"lmref_a26614832c9361d2"],
	["마법사",14591,"lmref_01cb9df3ac82dfb0"],
	["마법사",14651,"lmref_066e9e2396be007d"],
	["마법사",20401,"lmref_ff2bd7296caefb95"],
	["마법사",15671,"lmref_8e4cc79b087cda8c"],
	["다크엘프",17011,"lmref_dfbd818ce40011d7"],
	["다크엘프",18898,"lmref_fdf722abfe5650d8"],
	["다크엘프",16991,"lmref_c76ec0db67c437ba"],
	["암흑기사",17621,"lmref_ffdd810d25ded5b2"],
	["암흑기사",16191,"lmref_a1f8afedc9267a52"],
	["암흑기사",16111,"lmref_e25256a9873cf3bd"],
	["신성검사",15751,"lmref_ad9806629793b64f"],
	["신성검사",24824,"lmref_449b0ee31564e7cd"],
	["신성검사",24704,"lmref_71f7bfc9e4ba7e88"],
	["신성검사",15831,"lmref_09026ad2bda3b488"],
	["총사",14511,"lmref_d96b512d571c5c28"],
	["총사",14541,"lmref_7c7466d70494bc40"],
	["총사",16591,"lmref_b259f7a197cd80de"],
	["총사",17892,"lmref_e2b0c9e5853c0c6f"],
	["총사",17984,"lmref_ecd9e8cda15d1a36"],
	["투사",16611,"lmref_9d50b0a9ce46b94c"],
	["투사",18841,"lmref_16719fbd0700a72f"],
	["투사",16691,"lmref_8588127ac9c42fb2"],
	["군주",19033,"lmref_8404dcf0c5b1804f"],
	["군주",15411,"lmref_d8b163f67b016204"],
	["군주",15451,"lmref_7201c82fb37b81ff"],
	["군주",21988,"lmref_118e8fcbce796ace"],
]
## Skills the audit held only by prerequisites among ROWS: [직업, 연쇄 스킬, 선행 스킬...].
## (가드 브레이크(임팩트)는 선행이 풀려도 자기 스킬서 판매처가 혈맹 상인이다.)
const CHAINS: Array = [
	["기사","lmref_fb143a49d490fdf7","lmref_63985e6f425023b4"],
	["뇌신","lmref_bd165e9af39e2c0a","lmref_f7afaf54afcbb439"],
	["신성검사","lmref_a017581f0f61fcfb","lmref_449b0ee31564e7cd"],
	["총사","lmref_17885b5e502adeba","lmref_d96b512d571c5c28"],
	["투사","lmref_f6a4a772d63b7d68","lmref_9d50b0a9ce46b94c"],
	["군주","lmref_a0c2f61a56ba3bda","lmref_8404dcf0c5b1804f"],
]
## Skills whose own spell names no prerequisite while the spells inside them do.
const PARTS: Array = [
	["광전사","lmref_064df1adea03e71e"], # 타이탄(라이징)
	["광전사","lmref_991edc118ba88506"], # 버닝 하트
	["투사","lmref_208924e5590c6fdb"], # 각성(안타라스)
	["투사","lmref_bafcca9e047e2fd3"], # 각성(린드비오르)
	["투사","lmref_c03098fc8eec3823"], # 각성(발라카스)
]
const GACHA_GRADES: Array = [1, 4]
const MERGE_GRADES: Array = [4, 5, 32]
## Quick slot presses a sample may need (a hit can miss).
const PRESSES: int = 6
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var base_consumable: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_CARD_EXTRA_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

## --- without tables -----------------------------------------------------------

func rules() -> void:
	check(ROWS.size() == 61, "61 class skill rows")
	var cards: Dictionary = {}
	var clan: int = 0
	for row: Array in ROWS:
		cards[int(row[1])] = true
		check(EXTRA.has_card(int(row[1])), "row card is listed: %s %d" % [row[0], row[1]])
		if EXTRA.CARDS.get(int(row[1])) == EXTRA.CLAN: clan += 1
	check(cards.size() == EXTRA.CARDS.size() and cards.size() == 59, "59 distinct cards, all listed")
	check(clan == 31 and ROWS.size() - clan == 30, "31 clan-merchant rows and 30 drop/event-only rows")
	# The weight rule: one minimum unit per new card, the grade scaled back.
	var pool: Array = [{"card_id":1,"weight":300000,"grade_id":1},{"card_id":2,"weight":600000,"grade_id":1},{"card_id":3,"weight":96,"grade_id":4},{"card_id":4,"weight":195,"grade_id":4},{"card_id":5,"weight":99709,"grade_id":1}]
	var plan: Dictionary = EXTRA.redistribute(pool, {1:[10], 4:[11, 12]})
	var total: int = 0
	var grade: Dictionary = {}
	for index: int in pool.size():
		total += int(plan.weights[index])
		grade[int(pool[index].grade_id)] = int(grade.get(int(pool[index].grade_id), 0)) + int(plan.weights[index])
	for row: Dictionary in plan.added:
		total += int(row.weight)
		grade[int(row.grade_id)] = int(grade.get(int(row.grade_id), 0)) + int(row.weight)
		check(row.get("approximation") == EXTRA.APPROXIMATION, "added rows carry the TWILIGHT approximation mark")
	check(total == 1000000 and grade[1] == 999709 and grade[4] == 291, "pool and grade totals stay original " + str(grade))
	var by_card: Dictionary = {}
	for row: Dictionary in plan.added: by_card[int(row.card_id)] = int(row.weight)
	check(by_card[10] <= int(plan.weights[0]) and by_card[10] > 0 and by_card[11] == by_card[12] and by_card[11] <= int(plan.weights[2]), "a new card weighs one minimum unit of its grade " + JSON.stringify(plan))
	check(EXTRA.redistribute(pool, {5:[13]}).is_empty(), "a grade the pool does not have gains nothing")
	# The three owners call the rule.
	var tickets: String = FileAccess.get_file_as_string("res://scripts/shop/source523_inventory_tickets.gd")
	check(tickets.contains("SKILL_EXTRA.ticket_entries(int(grant.pool_id),pool_entries(int(grant.pool_id)))"), "owned tickets / packs / market draws build candidates with the extra cards")
	check(FileAccess.get_file_as_string("res://scripts/shop/source523_cash_packages.gd").contains("SKILL_EXTRA.pool_plan(int(product.ClassID), plain)"), "cash draw packs use the same rule")
	check(FileAccess.get_file_as_string("res://scripts/cards/skill_card523.gd").contains("SKILL_EXTRA.has_card(int(raw.ID))"), "synthesis results admit the extra cards")

## --- with the 523 tables: every class ------------------------------------------

func job_pools(tickets) -> Dictionary:
	var found: Dictionary = {}
	for key: String in tickets.document.get("pools", {}):
		var rows: Array = tickets.document.pools[key]
		if rows.is_empty() or int(SOURCE.row("BuffCard", int(rows[0].card_id)).get("BuffCardDeckID", 0)) != EXTRA.DECK: continue
		var drawn: Dictionary = tickets._candidates([{"pool_id":int(key), "count":1}])
		if drawn.get("ok", false) and drawn.get("category") == tickets.SKILL_BOOKS: found[int(key)] = {"rows":rows, "candidates":drawn.pools[key]}
	return found

func pools_of_ticket(grants: Array, pools: Dictionary) -> Dictionary:
	var cards: Dictionary = {}
	for grant: Dictionary in grants:
		for candidate: Dictionary in pools[int(grant.pool_id)].candidates: cards[int(candidate.entry.spell_card_id)] = true
	return cards

func grade_sums(rows: Array, weight_of: Callable) -> Dictionary:
	var sums: Dictionary = {}
	for row: Variant in rows:
		var pair: Array = weight_of.call(row)
		sums[int(pair[0])] = int(sums.get(int(pair[0]), 0)) + int(pair[1])
	return sums

## The values of one bonus type in the original SpellBonus rows of a spell.
func spell_values(spell: int, type: String) -> Array:
	var values: Array = []
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", "")) == type: values.append(int(bonus.Value))
	return values

## {child spell: the skills it needs}, read from the original rows alone.
func original_needs(catalog: Object, spell: int, above: Array, into: Dictionary) -> void:
	for child: int in spell_values(spell, "SpellClassID"):
		var needs: Array = above.duplicate()
		for required: int in spell_values(child, "RequiredSpellClassID"): needs.append(str(catalog.source523.record_for_spell(required)))
		into[child] = needs
		original_needs(catalog, child, needs, into)

## The skill itself opens without a prerequisite; each part of it works only
## while the skills its own original row names are learned.
func parts_contract(job: String, catalog: Object, id: String) -> void:
	var record: Dictionary = catalog.record_for(id)
	var label: String = "%s %s" % [job, record.get("name", id)]
	var spec: Dictionary = record.get("source_approx523", {})
	if not check(not spec.is_empty(), label + " reads its original rows"): return
	var main: int = int(spec.spell_id)
	check(spell_values(main, "RequiredSpellClassID").is_empty(), "%s: original spell %d names no prerequisite" % [label, main])
	var needs: Dictionary = {}
	original_needs(catalog, main, [], needs)
	var all: Array = []
	for list: Array in needs.values():
		for skill: String in list:
			if skill not in all: all.append(skill)
	if not check(not all.is_empty() and not all.has(""), "%s: its parts name known skills %s" % [label, all]): return
	var held: Dictionary = catalog.learned.duplicate()
	for skill: String in all + [id]: catalog.learned.erase(skill)
	catalog.revision += 1
	check(catalog.reason(record, true).is_empty(), "%s opens without a prerequisite (%s)" % [label, catalog.reason(record, true)])
	var rows: Array = spec.rows + spec.invokes
	var gated: int = 0
	for learned: Array in [[], all] + all.map(func(skill: String) -> Array: return [skill]):
		var have: Dictionary = {id:1}
		for skill: String in learned: have[skill] = 1
		var want: Array = []
		for row: Dictionary in rows:
			var part: int = int(row.get("part", 0))
			if not check(part == 0 or needs.has(part), "%s: part %d is one of its original children" % [label, part]): return
			if needs.get(part, []).all(func(skill: String) -> bool: return have.has(skill)): want.append(row)
			elif learned.is_empty(): gated += 1
		var works: Array = []
		for part: Dictionary in catalog.SOURCE523.approx_parts(spec, have): works.append_array(part.rows + part.invokes)
		check(works.size() == want.size() and want.all(func(row: Dictionary) -> bool: return works.has(row)), "%s with %s: %d of %d parts work, the original says %d" % [label, learned, works.size(), rows.size(), want.size()])
	check(gated > 0, "%s: some parts wait for their own skill" % label)
	catalog.learned = held
	catalog.revision += 1
	evidence["parts_" + id] = {"job":job, "name":str(record.get("name", "")), "needs":needs, "rows":rows.size(), "gated":gated}

func contract_job(job: String) -> void:
	if not check(QA.enter_game(w, job), "enter " + job): return
	await frames(3)
	w.level = 99
	var class_id: int = STACK.current_class(w)
	var tickets = w.source_shop.inventory_tickets
	var pools: Dictionary = job_pools(tickets)
	check(not pools.is_empty(), job + " has original skill card draw pools")
	var drawable: Dictionary = {}
	for pool_id: int in pools:
		var entry: Dictionary = pools[pool_id]
		var original: Dictionary = grade_sums(entry.rows, func(r: Dictionary) -> Array: return [int(r.grade_id), int(r.weight)])
		var shown: Dictionary = grade_sums(entry.candidates, func(c: Dictionary) -> Array: return [int(SOURCE.row("BuffCard", int(c.entry.spell_card_id)).GradeID), int(c.weight)])
		check(original == shown, "%s pool %d keeps each grade's original total %s / %s" % [job, pool_id, original, shown])
		for candidate: Dictionary in entry.candidates:
			if int(candidate.weight) > 0: drawable[int(candidate.entry.spell_card_id)] = int(candidate.entry.item_class_id)
	# A class draw pack and its ticket deliver the same extended pool.
	var packs: int = 0
	var disclosed: int = 0
	for ticket_id: int in tickets.ticket_ids():
		var key: String = str(ticket_id)
		var grants: Array = tickets.ticket(ticket_id).get("grants", [])
		if grants.is_empty() or not grants.all(func(g: Dictionary) -> bool: return pools.has(int(g.pool_id))): continue
		var definition: Dictionary = CASH.definition(int(key))
		if definition.get("kind") != "gotcha": continue
		var item: Dictionary = DROPS.variant_item(DROPS.definition_id(key).get("native_record", {}), 1)
		# A deleted event pack (e.g. #293372 "[BM][2406019] 스킬 카드 뽑기팩(마검사)
		# - 24/08/28 삭제") is a removed item (removed_items523, user decision
		# 2026-12-08, docs/ITEMS523_REMOVAL.md, 51668ae80): it has no
		# probability list and is not one of the class's live packs.
		if RETIRED.record(item):
			check(not BOX.disclosed(item, class_id) and BOX.bag_rows(item, class_id).is_empty(), "%s removed pack #%s shows no probability list" % [job, key])
			continue
		packs += 1
		for draw: Dictionary in definition.draws: check(int(draw.total) == 1000000, "%s pack #%s draw total stays 1,000,000" % [job, key])
		# The original probability list (Probability_All) of the same item.
		if LABELS.row(int(key)).get("IsShowProbability") == true and BOX.is_skill_draw(item):
			var listed: Dictionary = {}
			var percent: float = 0.0
			for row: Dictionary in BOX.bag_rows(item, class_id):
				listed[int(row.item_class_id)] = true
				percent += float(row.percent)
			disclosed += 1
			check(BOX.disclosed(item, class_id) and absf(percent - 100.0 * (definition.draws as Array).size()) < 0.001, "%s #%s probability list totals 100%% per draw (%f)" % [job, key, percent])
			for row: Array in ROWS:
				var card_id: int = int(row[1])
				if row[0] == job and drawable.has(card_id) and pools_of_ticket(grants, pools).has(card_id): check(listed.has(int(drawable[card_id])), "%s #%s probability list shows card %d's book" % [job, key, card_id])
		if packs >= 3 and disclosed > 0: break
	check(packs > 0, job + " original draw pack definitions read the extended pools")
	check(disclosed > 0, job + " an original draw ticket shows its probability list")
	var merge: Dictionary = {}
	for grade_id: int in MERGE_GRADES:
		for candidate: Dictionary in w.skill_cards523.merge_candidates(grade_id): merge[int(candidate.card_id)] = int(candidate.item_class_id)
	var catalog = w.original_skills.catalog
	var adapter = BOOK._adapter(catalog)
	var rows: Array = []
	for row: Array in ROWS:
		if row[0] != job: continue
		var card_id: int = int(row[1])
		var grade_id: int = int(SOURCE.row("BuffCard", card_id).get("GradeID", 0))
		var result: Dictionary = {"card":card_id, "grade":grade_id, "skill":str(row[2])}
		if grade_id in GACHA_GRADES:
			result["gacha"] = drawable.has(card_id)
			check(drawable.has(card_id), "%s card %d (grade %d) is in its draw pool" % [job, card_id, grade_id])
		if grade_id in MERGE_GRADES:
			result["merge"] = merge.has(card_id)
			check(merge.has(card_id), "%s card %d (grade %d) is a synthesis result" % [job, card_id, grade_id])
		for book: int in [int(drawable.get(card_id, 0)), int(merge.get(card_id, 0))]:
			if book <= 0: continue
			var record: Dictionary = DROPS.variant_item(DROPS.definition_id(str(book)).get("native_record", {}), 1)
			var spec: Dictionary = NF.full(record).get("source_use_spec", {})
			var identity: Dictionary = BOOK.resolve(adapter, spec)
			check(STACK.profile(record).get("kind") == "skill_book" and int(spec.get("card_id", 0)) == card_id, "%s book #%d is a usable original skill book of card %d" % [job, book, card_id])
			check(str(identity.get("local_skill_id", "")) == str(row[2]), "%s book #%d teaches %s" % [job, book, row[2]])
			var school: String = mastery_school(spec)
			var limit: String = BOOK.source_limit_problem(w, spec)
			check(limit.is_empty(), "%s meets the original class rule of book #%d (%s)" % [job, book, limit])
			var skill: Dictionary = catalog.record_for(str(row[2]))
			var reason: String = catalog.reason(skill, true) if not catalog.owned(skill) else ""
			check(reason.is_empty(), "%s can learn %s from book #%d (%s)" % [job, skill.get("name", row[2]), book, reason])
			result["book"] = book
			if not school.is_empty():
				result["spell_group_school"] = school
				catalog.schools[job] = "water"
		rows.append(result)
	# A chained skill: blocked only by its prerequisite, open once that is learned.
	for chain: Array in CHAINS:
		if chain[0] != job: continue
		var chained: Dictionary = catalog.record_for(str(chain[1]))
		var before: String = catalog.reason(chained, true)
		for prerequisite: Variant in chain.slice(2): catalog.learned[str(prerequisite)] = 1
		catalog.revision += 1
		var after: String = catalog.reason(chained, true)
		for prerequisite: Variant in chain.slice(2): catalog.learned.erase(str(prerequisite))
		catalog.revision += 1
		check(before.begins_with("선행 스킬 필요") and after.is_empty(), "%s %s opens after %s (%s → %s)" % [job, chained.get("name", chain[1]), chain.slice(2), before, after])
		evidence["chain_" + str(chain[1])] = {"job":job, "name":str(chained.get("name", "")), "before":before, "after":after}
	for whole: Array in PARTS:
		if whole[0] == job: parts_contract(job, catalog, str(whole[1]))
	# Another class never draws or synthesizes a card it cannot learn.
	for card_id: int in drawable:
		check(CASH.skill_draw_allows_class(SOURCE.row("BuffCard", card_id), class_id), "%s pool card %d is learnable by the class" % [job, card_id])
	evidence[job] = rows

## An original IsRequireSpellGroupMastery book (요정 불 정령) is learned in its
## own spell group: the elf's school is set to it (the original class rule).
func mastery_school(spec: Dictionary) -> String:
	if not spec.get("source_spell_group_mastery_required", false): return ""
	var groups = w.spell_group_conversion
	var wanted: int = int(groups.members.get(int(spec.spell_class_id), {}).get("SpellGroupID", -1))
	var catalog = w.original_skills.catalog
	for school: String in ["water", "earth", "wind", "fire"]:
		catalog.schools[str(w.job_class)] = school
		if int(groups.current_group()) == wanted:
			var other: String = "water" if school != "water" else "fire"
			catalog.schools[str(w.job_class)] = other
			check(not BOOK.source_limit_problem(w, spec).is_empty(), "%s: another spell group cannot learn spell %d" % [w.job_class, int(spec.spell_class_id)])
			catalog.schools[str(w.job_class)] = school
			return school
	check(false, "%s: spell %d has an original spell group" % [w.job_class, int(spec.spell_class_id)])
	return ""

## --- runtime samples through the real UI ---------------------------------------

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func touch(at: Vector2, pressed: bool, index: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5) if is_instance_valid(control) else Vector2.INF

func close_popups() -> void:
	for attempt: int in 10:
		var stage: Variant = hud.get("card_reveal_stage")
		if not is_instance_valid(stage): break
		if stage.has_method("close_reveal"): stage.call("close_reveal")
		await process_frame
	hud.set("card_reveal_stage", null)
	for child: Node in hud.get_children():
		if str(child.name).begins_with("CardRevealLayer"): hud.remove_child(child); child.free()
	var gacha: Variant = hud.original_main_ui_controller._feature_windows.get("card_gacha") if is_instance_valid(hud.get("original_main_ui_controller")) else null
	if gacha != null and gacha.has_method("is_open") and gacha.is_open(): gacha.close()
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()
	await frames(2)

func open_bag() -> bool:
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	await close_popups()
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace != null and hud.workspace.visible: hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func reference(name: String) -> String:
	for entry: Dictionary in hud.lineage_inventory_ui._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name: return ref
	return ""

func slot_point(ref: String) -> Vector2:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in 60:
		if view._hits.has(ref):
			var control: Control = view._hits[ref].control
			var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
			if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0, -60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

## Bag touch: once (사용 shown), once more (used).
func use_from_bag(name: String) -> Dictionary:
	if not await open_bag(): return {"error":"bag"}
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	var at: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	if not at.is_finite(): return {"error":"slot", "ref":ref}
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: int = int(w.inventory.get(name, 0))
	await tap(at)
	await tap(at)
	var message: String = str(hud.message_label.text)
	await frames(3)
	return {"used":before - int(w.inventory.get(name, 0)), "message":message}

## The catalog's 테스트 아이템 지급 (name and quantity on the phone pack).
func grant(item_class_id: int, amount: int) -> String:
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(item_class_id))
	if record.is_empty():
		# The phone pack lists no full item catalog: the original record joins
		# the catalog the grant tool searches (as a full-catalog build lists it).
		record = DROPS.variant_item(DROPS.definition_id(str(item_class_id)).get("native_record", {}), 1)
		if record.is_empty(): return ""
		w.catalog_db["아이템"].append(record)
		w._index_catalog_item_sources()
		evidence["catalog_registered"] = evidence.get("catalog_registered", []) + [item_class_id]
	hud.playtest_catalog_grant_requested.emit(str(record.name), amount)
	await frames(2)
	return str(record.name)

func book_names(item_class_id: int) -> Array:
	var names: Array = []
	for uid: Variant in w.item_instances:
		if int(STACK.proof(w, str(uid)).get("receipt", {}).get("item_class_id", 0)) == item_class_id: names.append(str(w.item_instances[uid].name))
	return names

func spawn_target():
	var actor = MONSTER.instantiate()
	w.monsters_root.add_child(actor)
	actor.setup({"name":"extra_skill_target","hp":60000,"lv":1,"mr":0,"ac":0}, w.player, w, null)
	actor.set_physics_process(false)
	actor.global_position = w.player.global_position + Vector2(w.tile_size * 0.3, 0)
	return actor

func open_detail(id: String) -> Node:
	if hud.workspace.visible: hud._close_workspace()
	hud.open_skills_workspace(id)
	await frames(2)
	var view = hud.skills_view
	if not is_instance_valid(view) or str(view.selected.get("id", "")) != id: return null
	view._process(1.0)
	return view

## 스킬 창 → 퀵슬롯 · 자동 → 왼쪽 1 → 퀵슬롯 터치 (대상 선택).
func quick_cast(skill_id: String, aim: bool = true) -> Dictionary:
	var catalog = w.original_skills.catalog
	var record: Dictionary = catalog.record_for(skill_id)
	if RULES.is_passive(catalog.resolve(record)): return {"passive":true, "learned":catalog.owned(record)}
	await close_popups()
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if not catalog.enabled(record): equip_for(record)
	var view = await open_detail(skill_id)
	if view == null: return {"error":"detail"}
	if view.quick_button.disabled: return {"error":"quick_disabled:" + str(view.quick_button.tooltip_text)}
	view.quick_button.pressed.emit()
	await frames(1)
	var picked: bool = false
	for b: Node in hud.workspace.find_children("*", "Button", true, false):
		if b is Button and (b as Button).text == "왼쪽 1" and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit(); picked = true; break
	await frames(1)
	var entry: Dictionary = w.quickslots[hud.quickslot_index(0)]
	if hud.workspace.visible: hud._close_workspace()
	if not picked or str(entry.get("skill_id", entry.get("id", ""))) not in [skill_id, str(record.name)]: return {"error":"register"}
	w.player.cancel_attack(); w.pending_attack.clear(); w.skill_cooldowns.clear(); w.skill_global_cooldown = 0
	for m: Node in w.monsters_root.get_children(): m.free()
	var target = spawn_target()
	w.selected_monster = target if aim else null
	w.hp = int(w._effective_max_hp() * 0.5); w.mp = w._effective_max_mp()
	var before := {"thp":target.hp, "mp":w.mp, "hp":w.hp, "buffs":w.active_skill_buffs.duplicate(true), "toggles":w.original_skills.toggles.duplicate(), "debuffs":w.original_skills.status.debuffs.size()}
	hud.message_label.text = ""
	w._update_hud(); await frames(1)
	var control: Control = hud.original_quickslot_control(0) if hud.has_method("original_quickslot_control") else null
	if control == null: control = hud.v20_quickslot_buttons[0]
	await tap(center(control))
	var result := {"pending":not w.pending_attack.is_empty(), "cooldown":float(w.skill_cooldowns.get(str(record.name), 0)), "mp":int(before.mp) - w.mp, "msg":str(hud.message_label.text)}
	if result.pending:
		var id: int = int(w.pending_attack.get("id", -1))
		w._release_player_attack(id); w._release_player_attack(id)
	for f: int in 12: w.combat_flights._physics_process(1.0 / 30.0)
	await frames(2)
	result["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	if result.pending and result.damage <= 0:
		# An area/timed hit lands after the cast motion.
		for f: int in 45:
			w.combat_flights._physics_process(1.0 / 30.0)
			await process_frame
		result["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	result["heal"] = w.hp - int(before.hp)
	result["buff"] = w.active_skill_buffs != before.buffs
	result["toggle"] = w.original_skills.toggles != before.toggles
	result["cast"] = result.pending or result.cooldown > 0 or result.mp > 0 or result.buff or result.toggle or result.heal > 0
	result["status"] = w.original_skills.status.debuffs.size() != int(before.debuffs)
	result["effect"] = result.damage > 0 or result.buff or result.heal > 0 or result.toggle or result.status
	w.pending_attack.clear(); w.player.cancel_attack()
	for m: Node in w.monsters_root.get_children(): m.free()
	w.selected_monster = null
	return result

## A skill with an original weapon rule gets a catalog weapon of that type.
func equip_for(record: Dictionary) -> void:
	for rec: Variant in w.item_db:
		if not rec is Dictionary or str(rec.get("slot", "")) != "weapon" or str(rec.get("name", "")).is_empty(): continue
		w.equipped_items["weapon"] = {"name":str(rec.name), "type":str(rec.get("type", "")), "slot":"weapon"}
		w._invalidate_equipment_static()
		if w.original_skills.catalog.enabled(record): return
	w.equipped_items.erase("weapon")
	w._invalidate_equipment_static()

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * w.tile_size
	grid.update()
	w.astar = grid
	w.player.global_position = Vector2.ONE * w.tile_size * 0.5

func enter(job: String) -> bool:
	if not check(QA.enter_game(w, job), "runtime enter " + job): return false
	await frames(4)
	w.set_process(false); w.player.set_physics_process(false); w.player.set_auto_enabled(false)
	w._clear_monsters(); w._clear_drops()
	# A fresh bag: the ledgers that name its physical stacks go back with it.
	w.consumable_service.import_state(base_consumable.duplicate(true))
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}
	w.patch523_owner_state_problem = ""
	w.level = 90; w.gold = 1000000000
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	setup_grid()
	hud.refresh_inventory(w.inventory)
	return true

## Draw packs opened from the bag until the target card joins the deck.
func gacha_sample(job: String, pack_id: int, card_id: int, skill_id: String) -> void:
	if not await enter(job): return
	var book: int = CASH.skill_book_for(card_id)
	var sample: Dictionary = {"pack":pack_id, "card":card_id, "book":book, "packs_used":0, "draws":0, "hits":0}
	var item: Dictionary = DROPS.variant_item(DROPS.definition_id(str(pack_id)).get("native_record", {}), 1)
	var opened: Variant = hud.original_main_ui_controller.try_open_feature_window("box_probability", [item, STACK.current_class(w)])
	var window: Variant = hud.original_main_ui_controller._feature_windows.get("box_probability")
	var shown: Array = []
	if window != null: for row: Dictionary in window.rows: shown.append(int(row.item_class_id))
	sample["probability_window"] = {"opened":opened is Dictionary and opened.get("handled", opened.get("ok", false)), "rows":shown.size(), "lists_target":shown.has(book)}
	check(shown.has(book), "%s: the original probability window of the draw pack lists book #%d %s" % [job, book, JSON.stringify(sample.probability_window)])
	if window != null and window.has_method("close"): window.close()
	await frames(2)
	for round: int in 6:
		var pack: String = await grant(pack_id, 10)
		sample["grant_" + str(round)] = [pack, str(hud.message_label.text)]
		if not check(not pack.is_empty() and int(w.inventory.get(pack, 0)) >= 1, "%s: 테스트 아이템 지급 puts the original draw pack in the bag" % job): return
		while int(w.inventory.get(pack, 0)) > 0 and w.skill_cards523.copies(card_id) == 0:
			var before: int = held_total()
			var used: Dictionary = await use_from_bag(pack)
			await close_popups()
			if not check(int(used.get("used", 0)) == 1, "%s: bag touch opens one draw pack %s" % [job, JSON.stringify(used)]): return
			sample.packs_used = int(sample.packs_used) + 1
			sample.draws = int(sample.draws) + held_total() - before
		if w.skill_cards523.copies(card_id) > 0: break
	sample["hits"] = w.skill_cards523.copies(card_id)
	check(book_count() == 0, "%s: no skill book is put in the bag" % job)
	if not check(int(sample.hits) > 0, "%s: repeated draw packs yield card %d %s" % [job, card_id, JSON.stringify(sample)]): evidence["gacha_%s_%d" % [job, card_id]] = sample; return
	await learn_and_cast(job, "", skill_id, sample)
	evidence["gacha_%s_%d" % [job, card_id]] = sample

func book_count() -> int:
	var count: int = 0
	for uid: Variant in w.item_instances:
		var spec: Dictionary = NF.full(STACK.proof(w, str(uid)).get("record", {})).get("source_use_spec", {})
		if spec.get("kind") == "source_skill_book": count += int(STACK.proof(w, str(uid)).get("remaining", 0))
	return count

func held_total() -> int:
	var total: int = 0
	for key: String in w.skill_cards523.state.get("owned", {}): total += int(w.skill_cards523.state.owned[key])
	return total

## `book_name` empty: the held card already taught the skill (카드 보유 = 습득).
func learn_and_cast(job: String, book_name: String, skill_id: String, sample: Dictionary) -> void:
	var catalog = w.original_skills.catalog
	var record: Dictionary = catalog.record_for(skill_id)
	var used: Dictionary = await use_from_bag(book_name) if not book_name.is_empty() else {"held_card":true}
	sample["learn"] = used
	if not check(catalog.owned(record), "%s: %s learns %s %s" % [job, book_name if not book_name.is_empty() else "the held card", record.get("name", skill_id), JSON.stringify(used)]): return
	var aim: bool = true
	var cast: Dictionary = await quick_cast(skill_id)
	# A missing material reads the original "%param%(이)(가) 부족합니다." (2026-11-30).
	var need_name: String = ""; var need_count: int = 0
	var costs: Dictionary = catalog.resolve(record).get("items", {})
	for item: String in costs:
		if str(cast.get("msg", "")) == preload("res://scripts/ui/use_refusal_text.gd").material(item): need_name = item; need_count = int(costs[item]); break
	if not need_name.is_empty():
		# The original spell material (명예 코인, 영혼석 …) from the same grant tool.
		sample["refused_first"] = cast.msg
		sample["material_grant"] = []
		var ids: Array[int] = LABELS.ids_by_name(need_name) + LABELS.ids_by_name(need_name + " (각인)")
		# The NPC shop sells the engraved reagents the spell counts (#1038);
		# a wallet material (명예 코인) comes from the grant tool.
		var bought: bool = false
		for goods: Dictionary in SOURCE.rows("MerchantGoods"):
			if bought or int(goods.get("ItemClassID", 0)) not in ids: continue
			var quote: Dictionary = w.source_shop.quote_merchant(int(goods.ID), need_count * PRESSES)
			if not quote.get("ok", false): continue
			bought = w.source_shop.buy_merchant(int(goods.ID), need_count * PRESSES, 1).get("ok", false) # Delivery.BAG, as the original store window
			if bought: sample.material_grant.append("shop:%d" % int(goods.ID))
		for id: int in ([] if bought else ids):
			if not DROPS.variant_item(DROPS.definition_id(str(id)).get("native_record", {}), 1).is_empty():
				for times: int in ceili(float(need_count) * PRESSES / 10.0): sample.material_grant.append(await grant(id, 10))
				break
		var held: Dictionary = {}
		for key: Variant in w.inventory:
			if str(key).contains(need_name): held[str(key)] = w.inventory[key]
		sample["material_held"] = held
		cast = await quick_cast(skill_id)
	if str(cast.get("msg", "")) == "사용할 수 없는 대상입니다":
		# A self spell: pressed again with no monster selected.
		sample["refused_first"] = cast.msg
		aim = false
		cast = await quick_cast(skill_id, aim)
	# A hit may miss: a few more presses must land one (as the usage sweep).
	for attempt: int in PRESSES - 1:
		if not cast.get("cast", false) or cast.get("effect", false): break
		cast = await quick_cast(skill_id, aim)
		sample["presses"] = attempt + 2
	sample["cast"] = cast
	if cast.get("passive", false): check(cast.learned, "%s: passive %s is learned" % [job, record.name])
	else: check(cast.get("cast", false) and cast.get("effect", false), "%s: quick slot touch casts %s with its effect %s" % [job, record.name, JSON.stringify(cast)])

## Skill card window → 합성: real attempts, then the success roll fixed for the target.
func merge_sample(job: String, material_card: int, grade_id: int, card_id: int, skill_id: String) -> void:
	if not await enter(job): return
	var cards = w.skill_cards523
	var books: Dictionary = cards._book_items()
	var material: int = int(books.get(material_card, 0))
	var rule: Dictionary = cards.merge_rule(grade_id)
	var sample: Dictionary = {"material":material, "attempts":0, "successes":0, "results":[]}
	var pool: Array = cards.merge_candidates(int(rule.get("SuccessGradeID", 0)))
	var index: int = -1
	for i: int in pool.size():
		if int(pool[i].card_id) == card_id: index = i
	if not check(material > 0 and index >= 0, "%s: synthesis to grade %d lists card %d among %d candidates" % [job, int(rule.get("SuccessGradeID", 0)), card_id, pool.size()]): return
	hud.open_skill_cards()
	await frames(2)
	var window: Variant = hud.original_main_ui_controller._feature_windows.get("skill_cards")
	if not check(window != null and window.is_open(), "%s: the original skill card window opens" % job): return
	if not press(window, "Nd_SkillCard_Tab/Btn_Compose_Off"): return
	for attempt: int in 4:
		var amount: int = int(rule.SourceAmount)
		# Material: the material card's books, each registered by a bag touch
		# (the first teaches the skill, the rest are duplicate cards).
		var name: String = await grant(material, amount + (1 if attempt == 0 else 0))
		hud._close_workspace()
		while int(w.inventory.get(name, 0)) > 0:
			var registered_book: Dictionary = await use_from_bag(name)
			if int(registered_book.get("used", 0)) != 1:
				check(false, "%s: bag touch registers book %s as a skill card %s" % [job, name, JSON.stringify(registered_book)]); return
		await close_popups()
		if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
		hud.open_skill_cards()
		await frames(2)
		window = hud.original_main_ui_controller._feature_windows.get("skill_cards")
		if not press(window, "Nd_SkillCard_Tab/Btn_Compose_Off"): return
		await frames(1)
		window._grade(grade_id)
		await frames(1)
		if attempt == 3:
			# The real roll stays in the game; only its seed is chosen here.
			cards.rng.state = seed_for(int(rule.SuccessProbability), pool.size(), index)
		var registered_ok: bool = press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Auto")
		await frames(1)
		sample["registered_" + str(attempt)] = [name, w.skill_cards523.spare(material_card), window.registered.duplicate(), registered_ok]
		if not press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose"): return
		await frames(1)
		sample["message_" + str(attempt)] = str(hud.message_label.text)
		await accept_review()
		sample.attempts = int(sample.attempts) + 1
		var result: Dictionary = window._fusion_result
		if result.get("success", false):
			sample.successes = int(sample.successes) + 1
			sample.results.append(int(result.result.card_id))
		await reveal(window)
		press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose")
		await frames(2)
	if not check(w.skill_cards523.copies(card_id) > 0 and book_count() == 0, "%s: synthesis yields card %d as a held skill card %s" % [job, card_id, JSON.stringify(sample)]): evidence["merge_%s_%d" % [job, card_id]] = sample; return
	hud._close_workspace()
	await frames(2)
	await learn_and_cast(job, "", skill_id, sample)
	evidence["merge_%s_%d" % [job, card_id]] = sample

func seed_for(probability: int, size: int, index: int) -> int:
	var rng := RandomNumberGenerator.new()
	for value: int in range(1, 2000000):
		rng.seed = value
		var before := rng.state
		if rng.randi_range(0, 999999) < probability and rng.randi_range(0, size - 1) == index: return before
	return 0

func tap_control(control: Control) -> void:
	for pressed: bool in [true, false]:
		touch(control.get_global_transform_with_canvas() * (control.size * 0.5), pressed, 14)

func press(window: RefCounted, suffix: String) -> bool:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	if not located.get("ok", false): return false
	var widget: Node2D = located.player.source_nodes[located.offset]
	var button: Control = widget.get_meta("source_button")._input_area
	if not is_instance_valid(button) or not button.is_visible_in_tree(): return false
	tap_control(button)
	return true

func accept_review() -> void:
	for count: int in 8:
		var dialog: Variant = hud.get_node_or_null("Root/TwilightConfirmation")
		if not is_instance_valid(dialog) or dialog.is_queued_for_deletion(): return
		tap_control(dialog.confirm_button)
		await process_frame

func reveal(window: RefCounted) -> void:
	var card: Node2D = window._scene.find_child("SkillFusionResultCard", true, false) if window._scene != null else null
	if card != null and card.source_nodes.has(1644):
		var button: Control = card.source_nodes[1644].get_meta("source_button")._input_area
		if button.is_visible_in_tree(): tap_control(button)
	await create_timer(1.3).timeout

func runtime() -> void:
	root.size = Vector2i(2048, 919)
	base_consumable = w.consumable_service.export_state().duplicate(true)
	# 일반: 기사 마이티 어택, 마법사 헤이스트, 투사 가드 브레이크 (모두 혈맹 상인) — 뽑기팩 반복.
	if not "--merge-only" in OS.get_cmdline_user_args():
		await gacha_sample("기사", 176972, 19171, "lmref_49d19e5aa8b83e21")
		await gacha_sample("마법사", 176992, 14901, "lmref_b772920cd4bea19f")
		await gacha_sample("투사", 177022, 16611, "lmref_9d50b0a9ce46b94c")
	# 합성: 마검사 일반 8장 → 플라잉 소드(영웅), 광전사 영웅 4장 → 가이아(전설), 광전사 전설
	# 2장 → 타이탄 스턴(신화, 공격), 신성검사 전설 2장 → 세인트 퍼니셔(신화) (모두 입수처 없음).
	await merge_sample("마검사", 23072, 1, 23192, "lmref_12391afd05611c98")
	await merge_sample("광전사", 15291, 4, 15311, "lmref_77f1a7f1516d1d08")
	await merge_sample("광전사", 15311, 5, 15101, "lmref_60e149ee8774c1ca")
	await merge_sample("신성검사", 24704, 5, 15831, "lmref_09026ad2bda3b488")

func run() -> void:
	rules()
	if not SOURCE.not_installed():
		snapshot_user("user://")
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000.0
		hud = w.hud
		if check(QA.enter_game(w, "기사"), "actual Main entry"):
			await frames(10)
			w.field_population.set_process(false)
			if not "--runtime-only" in OS.get_cmdline_user_args():
				for job: String in w.JOB_CLASS_ORDER: await contract_job(job)
			if "--runtime" in OS.get_cmdline_user_args() or "--runtime-only" in OS.get_cmdline_user_args(): await runtime()
		w.queue_free()
		await frames(4)
		restore_user("user://")
	print("SKILL_CARD_EXTRA_POOLS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not SOURCE.not_installed(), "extra skill card pools on actual Main")))
	quit(0 if failures.is_empty() else 1)
