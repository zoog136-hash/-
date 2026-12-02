extends RefCounted
## 523 스킬 카드 덱 (BuffCardDeck 41 "Spell", 원본 창 SkillCard_All): 합성과 강화.
## 수치는 523 표만 쓴다:
##   BuffCardRuleMergeView (덱 41)   일반 8장→영웅 1%, 영웅 4장→전설 12%, 전설 2장→신화 11%,
##                                   OnFailReward false
##   BuffCardLevelUp / LevelUpMapping / LevelUpProbability
##                                   카드·단계별 Cost, RequiredExperience, FailureExperience, 확률
##   BuffCardExperience / ExperienceMapping / ExperienceGrade
##                                   재료 카드가 주는 경험치·비용, 같은 등급끼리만
## 사용자 결정 2026-11-16 (표에 없는 규칙):
##   - 카드 = 아직 쓰지 않은(배우지 않은) 스킬서 아이템. 합성·강화 재료로 소모한다.
##   - 합성 실패: 재료는 모두 사라지고 아무것도 받지 않는다 (OnFailReward=false).
##   - 합성 결과: 목표 등급 카드 중 내 직업(SpellLearnLimit)이 배울 수 있는 카드에서 균등.
##   - 강화: 표의 3단계(0→1→2→3)만. 원본 창의 4단계 칸은 비워 둔다.
##   - 강화 비용 화폐: 아데나. 실패하면 FailureExperience를 받는다.
##   - 단계 효과: SpellBonus MinSpellLevel>0 행을 기존 주문 단계 소비자
##     (cards/relic_spell_effects.gd, 성물 스킬 레벨과 같은 경로)로 켠다.
## 사용자 요청 2026-11-30 (원본 523 카드 규칙):
##   - 스킬 카드는 변신 카드처럼 카드 보유 목록(덱 41, CharacterBased)에 쌓인다. 뽑기·합성·
##     다시 뽑기·재합성 결과는 스킬서 아이템이 아니라 카드 1장(state.owned[card_id] += 1)이다.
##     원본 스킬서도 BuffCardDrawer(변신 카드와 같은 분류)라 사용하면 카드가 등록된다.
##   - 카드 보유 = 스킬 습득: 카드를 처음 받으면 그 카드의 원본 스킬(스킬서와 같은 SpellClass
##     정체)을 배운다. 원본 직업 조건(SpellLearnLimit)·레벨이 아직 안 되면 카드만 보유하고,
##     레벨을 올리면 배운다(learn_pending).
##   - 첫 1장은 등록(습득) 카드, 나머지는 중복 카드: 합성·강화·다시 뽑기 재료는 중복 카드만
##     쓴다(변신 카드 합성과 같다). 스킬서로 이미 배운 카드는 받은 카드가 모두 중복이다.
##   - 기존 저장: 가방의 스킬서와 이미 배운 스킬·학습 영수증은 그대로 둔다. 가방의 스킬서를
##     쓰면 예전처럼 배우고, 이미 배운 스킬의 스킬서는 중복 카드 1장으로 등록된다.
## TWILIGHT 해석 (표에 없음, 문서에 기록):
##   - 강화 대상("덱 카드")은 스킬서를 써서 배운 카드(스킬서 학습 영수증의 card_id)와
##     보유한 카드(state.owned).
##   - 재료 경험치 비용 BuffCardExperience.Cost는 재료 1장마다, 강화 시도 비용
##     BuffCardLevelUp.Cost는 시도 1회마다 아데나로 낸다.
##   - 경험치 게이지는 현재 단계의 RequiredExperience에서 멈춘다(넘친 양은 사라짐, 견적에 표시).
##     시도하면 게이지를 비우고, 성공은 다음 단계 0부터, 실패는 FailureExperience로 채운다.
##   - 카드가 가르치는 스킬은 그 카드의 정상(TestItem false, 바로 학습 가능) 스킬서 중
##     원본 ItemClassID가 가장 작은 것의 SpellClass 정체로 찾는다(스킬서 학습과 같은 정체).
##   - 재료는 중복 스킬 카드(state.owned, 등록 1장 제외).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SERVER = preload("res://scripts/loot/current523_server_profile.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const TJ_SKILL = preload("res://scripts/tj/skill_retry523.gd")
const STAGE = preload("res://scripts/loot/patch523_stage_view.gd")
const SKILL_EXTRA = preload("res://scripts/cards/skill_card_extra523.gd")
const SAVE_KEY := "skill_card523"
const SCHEMA := 1
const DECK := 41
const PROBABILITY_SCALE := 1000000
const MAX_GOLD := 9007199254740991
## Card copies held in the deck (state key): {card_id: copies}.
const OWNED := "owned"
const MAX_COPIES := 1000000
const CARD_PREFIX := "card:"
const SKILL_BOOK = preload("res://scripts/loot/patch523_skill_book.gd")

var world: Object = null
var state: Dictionary = empty_state()
var preserved: Variant = null
var problem: String = ""
var rng := RandomNumberGenerator.new()
## Bumped whenever a card level can change (save load, enhancement): spell
## record caches that read levels key on it.
var revision: int = 0
var _quotes: Dictionary = {}
var _item_index: Dictionary = {}
var _item_index_key: int = -1

func _init() -> void:
	rng.randomize()

static func empty_state() -> Dictionary:
	return {"schema":SCHEMA, "cards":{}}

func configure(owner: Object) -> void:
	world = owner

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= 0 and float(value) <= 9007199254740991.0

static func validate(value: Variant) -> String:
	if not value is Dictionary: return "스킬 카드 저장 형식 오류"
	if (value as Dictionary).is_empty(): return ""
	if not _whole(value.get("schema")) or int(value.schema) != SCHEMA or not value.get("cards") is Dictionary: return "스킬 카드 저장 버전·값 오류"
	for key: Variant in value.cards:
		var entry: Variant = value.cards[key]
		if not key is String or not (key as String).is_valid_int() or not entry is Dictionary: return "스킬 카드 기록 오류"
		if not _whole(entry.get("level")) or int(entry.level) > 3 or not _whole(entry.get("exp")): return "스킬 카드 단계·경험치 오류"
	if value.has("swaps"):
		if not value.swaps is Dictionary: return "스킬 카드 다시 뽑기 기록 오류"
		for key: Variant in value.swaps:
			if not key is String or not (key as String).is_valid_int() or not _whole(value.swaps[key]): return "스킬 카드 다시 뽑기 기록 오류"
	if value.has(OWNED):
		if not value[OWNED] is Dictionary: return "스킬 카드 보유 기록 오류"
		for key: Variant in value[OWNED]:
			if not key is String or not (key as String).is_valid_int() or not _whole(value[OWNED][key]) or int(value[OWNED][key]) < 1 or int(value[OWNED][key]) > MAX_COPIES: return "스킬 카드 보유 기록 오류"
	return ""

func export_state() -> Variant:
	if preserved != null: return preserved
	return state.duplicate(true)

## Combat reads the same invalidation key as the detached save payload,
## but must not allocate an exported copy on every stat or skill query.
func spell_cache_key() -> int:
	return hash([revision, preserved if preserved != null else state])

func import_state(value: Variant) -> void:
	_quotes.clear()
	problem = ""
	preserved = null
	state = empty_state()
	revision += 1
	if value == null: return
	var invalid: String = validate(value)
	if not invalid.is_empty():
		problem = invalid
		preserved = value.duplicate(true) if value is Dictionary or value is Array else value
		return
	if (value as Dictionary).is_empty(): return
	for key: String in value.cards:
		state.cards[key] = {"level":int(value.cards[key].level), "exp":int(value.cards[key].exp)}
	if value.has("swaps"):
		state["swaps"] = {}
		for key: String in value.swaps: state.swaps[key] = int(value.swaps[key])
	if value.has(OWNED):
		state[OWNED] = {}
		for key: String in value[OWNED]: state[OWNED][key] = int(value[OWNED][key])

## Enhancement stage (0..3) of a deck-41 card. Unknown cards are 0.
func level(card_id: int) -> int:
	if not problem.is_empty(): return 0
	return int(state.cards.get(str(card_id), {}).get("level", 0))

func experience(card_id: int) -> int:
	return int(state.cards.get(str(card_id), {}).get("exp", 0))

## --- original rows -----------------------------------------------------------

func _admitted(set_id: Variant) -> bool:
	return bool(SERVER.allows(world, set_id).get("ok", false))

func card(card_id: int) -> Dictionary:
	var raw: Dictionary = SOURCE.row("BuffCard", card_id)
	return raw if int(raw.get("BuffCardDeckID", -1)) == DECK else {}

func grade_name(grade_id: int) -> String:
	var grade: Dictionary = SOURCE.row("Grade", grade_id)
	var text: String = str(SOURCE.row("DescData_Korean", int(grade.get("DescID", 0))).get("Description", ""))
	return text if not text.is_empty() else str(grade.get("Name", ""))

func card_name(card_id: int) -> String:
	var raw: Dictionary = card(card_id)
	var text: String = str(SOURCE.row("DescData_Korean", int(raw.get("DescID", 0))).get("Description", ""))
	return text if not text.is_empty() else str(raw.get("Name", ""))

func merge_rule(grade_id: int) -> Dictionary:
	var found: Array = []
	for row: Dictionary in SOURCE.rows("BuffCardRuleMergeView"):
		if int(row.get("BuffCardDeckID",-1)) == DECK and int(row.get("GradeID",-1)) == grade_id and _admitted(row.get("ServerLimitSetID",0)): found.append(row)
	return found[0] if found.size() == 1 else {}

## 확정 합성 — TWILIGHT 근사: the original 523 BuffCardRuleFixedMergeView deck-41
## rows (일반 414 → 영웅, 영웅 7 → 전설, 전설 8 → 신화) have IsUse false (off on
## the 523 servers); 사용자 지시 2026-12-01 "원본과 다른 건 검색해서 추정치 적용해"
## turns them on as written: SourceAmount duplicates always give one card of
## SuccessGradeID (this class's merge candidates), no failure record.
func fixed_merge_rule(grade_id: int) -> Dictionary:
	var found: Array = []
	for row: Dictionary in SOURCE.rows("BuffCardRuleFixedMergeView"):
		if int(row.get("BuffCardDeckID",-1)) == DECK and int(row.get("GradeID",-1)) == grade_id and _admitted(row.get("ServerLimitSetID",0)): found.append(row)
	return found[0] if found.size() == 1 else {}

## Next-stage LevelUp row of a card at `stage` ({} at the top or unmapped).
func levelup_row(card_id: int, stage: int) -> Dictionary:
	var found: Array = []
	for link: Dictionary in SOURCE.related("BuffCardLevelUpMapping", "BuffCardID", card_id):
		var row: Dictionary = SOURCE.row("BuffCardLevelUp", int(link.get("BuffCardLevelUpID", 0)))
		if not row.is_empty() and int(row.get("Level", -1)) == stage: found.append(row)
	return found[0] if found.size() == 1 else {}

func levelup_probability(levelup_id: int) -> int:
	var found: Array = SOURCE.related("BuffCardLevelUpProbability", "BuffCardLevelUpID", levelup_id)
	return int(found[0].get("Probability", -1)) if found.size() == 1 else -1

func max_stage(card_id: int) -> int:
	return SOURCE.related("BuffCardLevelUpMapping", "BuffCardID", card_id).size()

## Experience row a fed card gives ({Experience, Cost}).
func feed_row(card_id: int) -> Dictionary:
	var found: Array = SOURCE.related("BuffCardExperienceMapping", "BuffCardID", card_id)
	return SOURCE.row("BuffCardExperience", int(found[0].get("BuffCardExperienceID", 0))) if found.size() == 1 else {}

func feed_allowed(target_grade: int, source_grade: int) -> bool:
	for row: Dictionary in SOURCE.rows("BuffCardExperienceGrade"):
		if int(row.get("TargetCardGradeID",-1)) == target_grade and int(row.get("SourceCardGradeID",-1)) == source_grade: return true
	return false

## --- owned cards -------------------------------------------------------------

## Card copies of `card_id` held as cards in `from` (default: the live state).
func copies(card_id: int, from: Variant = null) -> int:
	var source: Dictionary = state if from == null else from
	return int(source.get(OWNED, {}).get(str(card_id), 0))

## Deck-41 cards registered by an original skill book (the learning receipts).
func book_cards() -> Dictionary:
	var found: Dictionary = {}
	if world == null: return found
	var receipts: Variant = world.consumable_service.get("source_skill_book_receipts")
	if not receipts is Array: return found
	for receipt: Variant in receipts:
		if receipt is Dictionary and _whole(receipt.get("card_id")) and not card(int(receipt.card_id)).is_empty(): found[int(receipt.card_id)] = true
	return found

## Duplicate copies of `card_id` (every copy but the one registered).
func spare(card_id: int, from: Variant = null, books: Variant = null) -> int:
	var by_book: Dictionary = book_cards() if books == null else books
	return maxi(0, copies(card_id, from) - (0 if by_book.has(card_id) else 1))

## Duplicate skill cards (synthesis / enhancement / reroll material), card-ID
## order: [{physical_id "card:<id>", name, card_id, card_name, grade_id, grade, remaining, locked}].
func materials(grade_id: int = -1) -> Array:
	var result: Array = []
	if world == null: return result
	var books: Dictionary = book_cards()
	var ids: Array = []
	for key: String in state.get(OWNED, {}): ids.append(int(key))
	ids.sort()
	for card_id: int in ids:
		var raw: Dictionary = card(card_id)
		if raw.is_empty(): continue
		if grade_id >= 0 and int(raw.GradeID) != grade_id: continue
		var extra: int = spare(card_id, null, books)
		if extra <= 0: continue
		var name_value: String = card_name(card_id)
		result.append({"physical_id":CARD_PREFIX + str(card_id), "name":name_value, "card_id":card_id, "card_name":name_value, "grade_id":int(raw.GradeID), "grade":grade_name(int(raw.GradeID)),
			"remaining":extra, "locked":false, "spell_class_id":int(raw.get("SpellClassID", 0))})
	return result

## The deck: cards registered by a skill book or held as cards, with stage info.
func deck_cards() -> Array:
	var result: Array = []
	if world == null: return result
	var books: Dictionary = book_cards()
	var ids: Dictionary = books.duplicate()
	for key: String in state.get(OWNED, {}): ids[int(key)] = true
	for card_id: int in ids:
		var raw: Dictionary = card(card_id)
		if raw.is_empty(): continue
		var stage: int = level(card_id)
		var next: Dictionary = levelup_row(card_id, stage)
		var total: int = copies(card_id) + (1 if books.has(card_id) else 0)
		result.append({"card_id":card_id, "name":card_name(card_id), "grade_id":int(raw.GradeID), "grade":grade_name(int(raw.GradeID)), "spell_class_id":int(raw.get("SpellClassID",0)),
			"level":stage, "max_level":max_stage(card_id), "exp":experience(card_id), "required_exp":int(next.get("RequiredExperience", 0)), "enhanceable":not next.is_empty(),
			"stage_descriptions":stage_descriptions(card_id), "count":total, "spare":maxi(0, total - 1)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.card_id) < int(b.card_id))
	return result

## --- card acquisition (카드 보유 = 스킬 습득) ------------------------------------

## The existing skill id a deck-41 card teaches (its original skill book's
## SpellClass identity, as the bag's skill-book learning resolves it), "" if none.
## Static card index (build stage / loading): every deck-41 card's book item
## and skill id, a pure function of the verified original selection, the
## reviewed skill bindings and this code. Read from the startup bake (a private
## build seed ships it); built once while Loading is shown when missing, a few
## cards per poll, and stored. skill_key / the book lookup answer from it.
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const INDEX_BAKE := "skill_card523_index"
const INDEX_SCHEMA := "twilight.skillcard523.index.v1"
## The scripts the index answers depend on (book pick, book projection and
## skill resolution); a change in any of them rebuilds it. Not the global code
## key: every app update would rebuild it on the phone.
const INDEX_CODE: Array[String] = [
	"res://scripts/cards/skill_card523.gd", "res://scripts/loot/patch523_skill_book.gd",
	"res://scripts/loot/current523_native_item_projection.gd", "res://scripts/loot/current523_native_fields.gd",
	"res://scripts/loot/patch523_monster_drops.gd", "res://scripts/loot/current523_native_stack.gd",
	"res://scripts/shop/source523_cash_packages.gd", "res://scripts/skills/player_skills523.gd",
	"res://scripts/resources/current523_definition_rows.gd",
]
var _index: Dictionary = {}
var _index_ready: bool = false
var _index_key: String = ""
var _index_pending: Array = []
var _index_building: Dictionary = {}

func index_ready() -> bool:
	return _index_ready

## One Loading step of the card index: true once it is in place (or cannot be
## made here: no definitions, skill pack or key; the lazy lookups stay).
func prepare_index_step(budget_usec: int = 12000) -> bool:
	if _index_ready: return true
	if world == null or world.get("original_skills") == null: return true
	var catalog: Object = world.original_skills.catalog
	var pack: Variant = catalog.get("source523")
	if pack == null or not pack.get("profiles") is Dictionary or (pack.get("profiles") as Dictionary).is_empty(): return true
	if _index_key.is_empty():
		var bindings_sha: String = FileAccess.get_sha256(preload("res://scripts/skills/player_skills523.gd").BINDINGS_PATH)
		_index_key = BAKE.key([INDEX_SCHEMA, SOURCE.verified_key(), bindings_sha, BAKE.code_key(INDEX_CODE), JSON.stringify(Engine.get_version_info())])
		if _index_key.is_empty(): return true
		var cached: Variant = BAKE.read(INDEX_BAKE, _index_key)
		if cached is Dictionary and cached.get("schema") == INDEX_SCHEMA and cached.get("cards") is Dictionary:
			_index = {}
			for key: Variant in cached.cards:
				var entry: Variant = cached.cards[key]
				if entry is Dictionary: _index[int(key)] = entry
			_index_ready = true
			return true
		_index_pending = []
		for row: Dictionary in SOURCE.related("BuffCard", "BuffCardDeckID", DECK): _index_pending.append(int(row.get("ID", 0)))
		_index_pending.sort()
		_index_building = {}
	var started: int = Time.get_ticks_usec()
	while not _index_pending.is_empty() and Time.get_ticks_usec() - started < budget_usec:
		var card_id: int = int(_index_pending.pop_back())
		if card_id <= 0: continue
		_index_building[card_id] = {"book": _book_item_for(card_id), "skill": _resolve_skill_key(card_id)}
	if not _index_pending.is_empty(): return false
	_index = _index_building
	_index_building = {}
	_index_ready = true
	var stored: Dictionary = {}
	for card_id: int in _index: stored[str(card_id)] = _index[card_id]
	BAKE.write(INDEX_BAKE, _index_key, {"schema": INDEX_SCHEMA, "cards": stored})
	return true

## card id -> skill id, for one definitions generation and one skill pack
## (SKILL_BOOK.resolve walks every class's spell profiles per card, and a level
## up asked it for every held card).
var _skill_keys: Dictionary = {}
var _skill_keys_source: Array = []
func skill_key(card_id: int) -> String:
	if world == null or world.get("original_skills") == null: return ""
	if _index_ready and _index.has(card_id): return str(_index[card_id].get("skill", ""))
	var source: Array = [SOURCE.cache_generation(), world.original_skills.catalog.get("source523")]
	if _skill_keys_source.size() != 2 or _skill_keys_source[0] != source[0] or not is_same(_skill_keys_source[1], source[1]):
		_skill_keys = {}
		_skill_keys_source = source
	if _skill_keys.has(card_id): return _skill_keys[card_id]
	var key: String = _resolve_skill_key(card_id)
	# Only once the skill pack's profiles are in: an early miss is not kept.
	var pack: Variant = source[1]
	if pack != null and pack.get("profiles") is Dictionary and not (pack.get("profiles") as Dictionary).is_empty(): _skill_keys[card_id] = key
	return key

func _resolve_skill_key(card_id: int) -> String:
	var book: int = _book_item_for(card_id)
	if book <= 0: book = int(load("res://scripts/shop/source523_cash_packages.gd").skill_book_for(card_id))
	if book <= 0: return ""
	var record: Dictionary = D.variant_item(D.definition_id(str(book)).get("native_record", {}), 1)
	var spec: Dictionary = NATIVE_FIELDS.full(record).get("source_use_spec", {})
	if spec.get("kind") != "source_skill_book" or int(spec.get("card_id", -1)) != card_id: return ""
	var catalog: Object = world.original_skills.catalog
	var identity: Dictionary = SKILL_BOOK.resolve(SKILL_BOOK._adapter(catalog), spec)
	return str(identity.get("local_skill_id", ""))

## Learns into `learned` (an exported catalog state) the skills of the held
## cards in `from` that this character can learn now: the class and level rule
## of the skill book (catalog.reason). [skill ids] learned.
func _learn_into(learned: Dictionary, from: Dictionary, only: Array = []) -> Array:
	var taught: Array = []
	if world == null or world.get("original_skills") == null: return taught
	var catalog: Object = world.original_skills.catalog
	var ids: Array = only if not only.is_empty() else from.get(OWNED, {}).keys().map(func(key: String) -> int: return int(key))
	# All held cards (a level up): a card whose original spell has no ordinary
	# learning row for this class at or below this level cannot be learned, so
	# its skill is not resolved (the first resolve of a card after a load reads
	# its book's whole definition; a level up resolved every held card).
	var native_class: Variant = null
	if only.is_empty():
		var source523: Variant = catalog.get("source523")
		var bindings: Variant = source523.get("bindings") if source523 != null else null
		if bindings is Dictionary: native_class = (bindings as Dictionary).get("class_ids", {}).get(str(world.job_class))
	for card_id: int in ids:
		if copies(card_id, from) < 1: continue
		if native_class != null and (not may_learn_at(card_id, int(native_class), int(world.level)) or _spell_skills_learned(card_id, catalog, learned)): continue
		var key: String = skill_key(card_id)
		if key.is_empty() or taught.has(key) or int(learned.learned.get(key, 0)) > 0: continue
		var record: Dictionary = catalog.record_for(key)
		if record.get("id") != key or bool(record.get("runtime_blocked", false)) or not catalog.permitted(record): continue
		if int(world.level) < catalog.minimum_level_for(record): continue
		var ready: bool = true
		var relations: Dictionary = catalog.relations.get(key, {})
		for required: String in relations.get("requires_skill", []):
			if int(learned.learned.get(required, 0)) < int(relations.get("requires_skill_level", {}).get(required, 1)): ready = false
		if not ready or not catalog.source_learning_status(record, true).is_empty(): continue
		learned.learned[key] = 1
		taught.append(key)
	return taught

## True when every skill bound to card `card_id`'s original spell is already
## learned in `learned` (an exported state): the card teaches nothing new.
## False when the binding cannot tell (named local / 엘븐 그래비티 books).
var _spell_keys: Dictionary = {}
var _spell_keys_source: Variant = null
func _spell_skills_learned(card_id: int, catalog: Object, learned: Dictionary) -> bool:
	var spell: int = int(card(card_id).get("SpellClassID", 0))
	if spell <= 0 or SKILL_BOOK.NAMED_LOCAL.has(spell) or spell == int(preload("res://scripts/skills/elven_gravity523.gd").SPELL): return false
	var source523: Variant = catalog.get("source523")
	var bindings: Variant = source523.get("bindings") if source523 != null else null
	if not bindings is Dictionary: return false
	if not is_same(_spell_keys_source, bindings):
		_spell_keys_source = bindings
		_spell_keys = {}
		var skills: Variant = (bindings as Dictionary).get("skills", {})
		if skills is Dictionary:
			for key: String in skills:
				var binding: Variant = skills[key]
				if not binding is Dictionary: continue
				var bound: Variant = (binding as Dictionary).get("spell_id")
				if not (bound is int or bound is float): continue
				if not _spell_keys.has(int(bound)): _spell_keys[int(bound)] = []
				_spell_keys[int(bound)].append(key)
	var keys: Array = _spell_keys.get(spell, [])
	if keys.is_empty(): return false
	for key: String in keys:
		if int(learned.learned.get(key, 0)) <= 0: return false
	return true

## Necessary for learning card `card_id`'s skill as native class `class_id` at
## `level`: its spell has an ordinary (non-tutorial) SpellLearnLimit row of
## that class at or below `level`. True when the rows cannot tell (no spell,
## no rows, the named local and 엘븐 그래비티 books whose host rules decide).
func may_learn_at(card_id: int, class_id: int, level: int) -> bool:
	var spell: int = int(card(card_id).get("SpellClassID", 0))
	if spell <= 0 or SKILL_BOOK.NAMED_LOCAL.has(spell) or spell == int(preload("res://scripts/skills/elven_gravity523.gd").SPELL): return true
	var rows: Array = SOURCE.related("SpellLearnLimit", "SpellClassID", spell)
	if rows.is_empty(): return true
	for row: Dictionary in rows:
		var row_class: Variant = row.get("ClassID")
		var row_level: Variant = row.get("CharacterMinLevel")
		if not (row_class is int or row_class is float) or not (row_level is int or row_level is float): return true
		if int(row_class) == class_id and row.get("IsTutorialSpell") == false and int(row_level) <= level: return true
	return false

## Adds one copy per entry of `card_ids` to the live deck and learns the new
## cards' skills. The caller saves (the live state is in the save) and then
## calls finish_cards(stage) or, when the save failed, rollback_cards(stage).
## {ok, reason, results[{card_id, name, grade_id, grade, spell_class_id, new, learned}], original_skill_state?}
func stage_cards(card_ids: Array) -> Dictionary:
	var issue: String = _base_problem()
	if not issue.is_empty(): return _fail(issue)
	var books: Dictionary = book_cards()
	var next: Dictionary = state.duplicate(true)
	if not next.has(OWNED): next[OWNED] = {}
	var results: Array = []
	var fresh: Array = []
	for value: Variant in card_ids:
		var card_id: int = int(value)
		var raw: Dictionary = card(card_id)
		if raw.is_empty(): return _fail("스킬 카드 정의를 찾을 수 없습니다 (%d)" % card_id)
		var before: int = copies(card_id, next)
		if before >= MAX_COPIES: return _fail("스킬 카드 보유 한도 초과")
		var new: bool = before == 0 and not books.has(card_id)
		next[OWNED][str(card_id)] = before + 1
		if new: fresh.append(card_id)
		results.append({"card_id":card_id, "source_buff_card_id":card_id, "name":card_name(card_id), "grade_id":int(raw.GradeID), "grade":grade_name(int(raw.GradeID)),
			"spell_class_id":int(raw.get("SpellClassID", 0)), "new":new, "category":"스킬 카드"})
	var stage: Dictionary = {"ok":true, "reason":"", "results":results, "before":state.duplicate(true), "revision":revision}
	if not fresh.is_empty() and world.get("original_skills") != null:
		var learned: Dictionary = world.original_skills.catalog.export_state()
		var taught: Array = _learn_into(learned, next, fresh)
		if not taught.is_empty():
			stage["original_skill_state"] = learned
			stage["taught"] = taught
			for entry: Dictionary in results:
				entry["learned"] = taught.has(skill_key(int(entry.card_id)))
	state = next
	revision += 1
	return stage

func rollback_cards(stage: Dictionary) -> void:
	if not stage.has("before"): return
	state = stage.before
	revision += 1

## After the save holding a staged deck: the learned skills go live.
func finish_cards(stage: Dictionary) -> void:
	if not stage.has("original_skill_state") or world.get("original_skills") == null: return
	var catalog: Object = world.original_skills.catalog
	catalog.learned = stage.original_skill_state.learned.duplicate(true)
	catalog.revision += 1
	for key: String in stage.get("taught", []): world.original_skills.refresh_buffs_after_learning(key)
	if world.has_method("_refresh_speed_modifiers"): world.call("_refresh_speed_modifiers")
	for key: String in stage.get("taught", []): _log("%s 습득 · 스킬 카드" % str(catalog.record_for(key).get("name", key)))

## Held cards whose skill was not yet learnable (level) are learned now (after
## a level up); the general save writes them. Returns the learned skill ids.
func learn_pending() -> Array:
	if world == null or world.get("original_skills") == null or not problem.is_empty() or state.get(OWNED, {}).is_empty(): return []
	if SOURCE.identity().is_empty(): return []
	var learned: Dictionary = world.original_skills.catalog.export_state()
	var taught: Array = _learn_into(learned, state)
	if taught.is_empty(): return []
	finish_cards({"original_skill_state":learned, "taught":taught})
	if world.has_method("_request_general_save"): world.call("_request_general_save")
	return taught

## Saves `card_ids` as acquired cards with `payload` in one save:
## {ok, reason, results, saved} (nothing changes when the save fails).
func acquire(card_ids: Array, payload: Dictionary = {}) -> Dictionary:
	var stage: Dictionary = stage_cards(card_ids)
	if not bool(stage.get("ok", false)): return stage
	var full: Dictionary = payload.duplicate()
	if stage.has("original_skill_state"): full["original_skill_state"] = stage.original_skill_state
	if world.call("_save_game", true, full) != OK:
		rollback_cards(stage)
		return _fail("스킬 카드 저장 실패")
	_commit_world(full)
	finish_cards(stage)
	return {"ok":true, "reason":"", "saved":true, "results":stage.results}

## UIBuffCardLevelUpDesc text per stage (1..4). The table's enhancement reaches
## stage 3; stage 4 text is listed but no enhancement reaches it.
func stage_descriptions(card_id: int) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in SOURCE.related("UIBuffCardLevelUpDesc", "BuffCardID", card_id):
		result[int(row.get("Level", 0))] = str(SOURCE.row("DescData_Korean", int(row.get("DescID", 0))).get("Description", ""))
	return result

func _in_deck(card_id: int) -> bool:
	for entry: Dictionary in deck_cards():
		if int(entry.card_id) == card_id: return true
	return false

## The book item of one card, as _book_items() gives it, without projecting
## every card drawer item: only the drawer items an ItemBonus row binds to a
## BuffCardID bonus of this card are checked (the book's card comes from that
## bonus), lowest ID first. The whole index cost seconds on the first level up
## after a load. A full index already built answers directly.
var _book_item_memo: Dictionary = {}
var _book_item_memo_key: int = -1
func _book_item_for(card_id: int) -> int:
	if _index_ready and _index.has(card_id): return int(_index[card_id].get("book", 0))
	if _item_index_key == SOURCE.cache_generation() and not _item_index.is_empty(): return int(_item_index.get(card_id, 0))
	if _book_item_memo_key != SOURCE.cache_generation():
		_book_item_memo = {}
		_book_candidates = {}
		_book_item_memo_key = SOURCE.cache_generation()
	if _book_item_memo.has(card_id): return _book_item_memo[card_id]
	if _book_candidates.is_empty(): _book_candidates = _book_candidate_items()
	var ids: Array = _book_candidates.get(card_id, [])
	var found: int = 0
	for id: int in ids:
		if _book_card_of(SOURCE.row("ItemClass", id)) == card_id:
			found = id
			break
	_book_item_memo[card_id] = found
	return found

## card id -> [drawer item ids] from the raw rows only (BuffCardID bonuses and
## their ItemBonus links), ascending.
var _book_candidates: Dictionary = {}
func _book_candidate_items() -> Dictionary:
	var result: Dictionary = {}
	var categories: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ItemCategory"):
		if str(row.get("Name","")) == "BuffCardDrawer": categories[int(row.ID)] = true
	var types: Dictionary = {}
	for row: Dictionary in SOURCE.rows("BonusType"):
		if str(row.get("Name","")) == "BuffCardID": types[int(row.ID)] = true
	if categories.is_empty() or types.is_empty(): return {-1: []}
	var cards: Dictionary = {}
	for bonus: Dictionary in SOURCE.rows_matching("Bonus", "BonusTypeID", types):
		var value: Variant = bonus.get("Value")
		if value is int or value is float: cards[int(bonus.ID)] = int(value)
	for link: Dictionary in SOURCE.rows_matching("ItemBonus", "BonusID", cards):
		var owner: Dictionary = SOURCE.row("ItemClass", int(link.get("ItemClassID", 0)))
		if owner.is_empty() or not categories.has(int(owner.get("CategoryID", -1))): continue
		var card_id: int = cards[int(link.BonusID)]
		if not result.has(card_id): result[card_id] = []
		if not result[card_id].has(int(owner.ID)): result[card_id].append(int(owner.ID))
	for card_id: int in result: result[card_id].sort()
	if result.is_empty(): result[-1] = []
	return result

## The card a drawer item teaches as a learnable book (-1 when it is not one).
func _book_card_of(row: Dictionary) -> int:
	if row.get("TestItem") != false: return -1
	var record: Dictionary = D.variant_item(D.definition_id(str(int(row.ID))).get("native_record", {}), 1)
	if record.is_empty(): return -1
	var spec: Dictionary = NATIVE_FIELDS.full(record).get("source_use_spec", {})
	if spec.get("kind") != "source_skill_book" or spec.get("activation_status") != "unrestricted" or int(spec.get("deck_id",-1)) != DECK: return -1
	if STACK.supply_profile(record).is_empty(): return -1
	return int(spec.get("card_id", 0))

## Skill book items per deck-41 card: the lowest original ItemClassID whose
## native record is an unrestricted (learnable) skill book of that card.
func _book_items() -> Dictionary:
	if _item_index_key == SOURCE.cache_generation() and not _item_index.is_empty(): return _item_index
	_item_index_key = SOURCE.cache_generation()
	_item_index = {}
	var categories: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ItemCategory"):
		if str(row.get("Name","")) == "BuffCardDrawer": categories[int(row.ID)] = true
	if categories.is_empty(): return _item_index
	var rows: Array = SOURCE.rows_matching("ItemClass", "CategoryID", categories)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.ID) < int(b.ID))
	for row: Dictionary in rows:
		var card_id: int = _book_card_of(row)
		if card_id < 0: continue
		if not _item_index.has(card_id): _item_index[card_id] = int(row.ID)
	return _item_index

## Target-grade cards a synthesis can give this character: deck 41, IsMergeOut,
## this server, no date window, learnable by the current class, with a book item.
func merge_candidates(grade_id: int) -> Array:
	var result: Array = []
	var class_id: int = STACK.current_class(world)
	if class_id <= 0: return result
	var books: Dictionary = _book_items()
	for raw: Dictionary in SOURCE.related("BuffCard", "BuffCardDeckID", DECK):
		if int(raw.get("GradeID",-1)) != grade_id: continue
		# TWILIGHT 근사: the extra cards (skill_card_extra523.gd) are synthesis
		# results of their own grade although the original rows exclude them.
		var extra: bool = SKILL_EXTRA.has_card(int(raw.ID))
		if not extra and raw.get("IsNoMergeOut") != false: continue
		if not extra and SOURCE.row("BuffCardSourceView", int(raw.ID)).get("IsMergeOut") != true: continue
		if int(raw.get("StartDateTimeID",0)) != 0 or int(raw.get("EndDateTimeID",0)) != 0 or not _admitted(raw.get("ServerLimitSetID",0)): continue
		if not books.has(int(raw.ID)): continue
		var learnable: bool = false
		for limit: Dictionary in SOURCE.related("SpellLearnLimit", "SpellClassID", int(raw.get("SpellClassID", 0))):
			if int(limit.get("ClassID",-1)) == class_id and limit.get("IsTutorialSpell") == false: learnable = true
		if learnable: result.append({"card_id":int(raw.ID), "name":card_name(int(raw.ID)), "item_class_id":int(books[int(raw.ID)])})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.card_id) < int(b.card_id))
	return result

## --- material selection ------------------------------------------------------

func _fail(reason: String, extra: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"ok":false, "reason":reason}
	result.merge(extra, true)
	return result

## Resolves {physical_id: quantity} (or, when empty, the first `amount` usable
## books of `grade_id` in physical-ID order) into stage_debit requests.
func _select(selection: Dictionary, grade_id: int, amount: int, require_exact: bool) -> Dictionary:
	var pool: Dictionary = {}
	for entry: Dictionary in materials(grade_id): pool[str(entry.physical_id)] = entry
	var chosen: Array = []
	var total: int = 0
	if selection.is_empty():
		var ids: Array = pool.keys(); ids.sort()
		for uid: String in ids:
			if total >= amount: break
			var entry: Dictionary = pool[uid]
			if bool(entry.locked): continue
			var take: int = mini(int(entry.remaining), amount - total)
			chosen.append({"entry":entry, "quantity":take}); total += take
	else:
		var ids: Array = selection.keys(); ids.sort()
		for uid: Variant in ids:
			var entry: Dictionary = pool.get(str(uid), {})
			if entry.is_empty(): return _fail("고른 스킬 카드가 없거나 등급이 다릅니다")
			if bool(entry.locked): return _fail("잠긴 스킬 카드는 재료로 쓸 수 없습니다")
			var take: Variant = selection[uid]
			if not _whole(take) or int(take) < 1 or int(take) > int(entry.remaining): return _fail("스킬 카드 재료 수량 오류")
			chosen.append({"entry":entry, "quantity":int(take)}); total += int(take)
	if require_exact and total != amount: return _fail("같은 등급 스킬 카드 %d장이 필요합니다 (선택 %d장)" % [amount, total])
	var requests: Array = []
	var shown: Array = []
	for pick: Dictionary in chosen:
		var entry: Dictionary = pick.entry
		requests.append({"physical_id":str(entry.physical_id), "card_id":int(entry.card_id), "quantity":int(pick.quantity), "expected_spare":int(entry.remaining)})
		shown.append({"physical_id":str(entry.physical_id), "name":str(entry.name), "card_id":int(entry.card_id), "card_name":str(entry.card_name), "quantity":int(pick.quantity)})
	return {"ok":true, "requests":requests, "materials":shown, "count":total}

## Removes the requested duplicate copies from a copy of the live state:
## {ok, reason, state}. The registered copy is never taken.
func _debit(requests: Array) -> Dictionary:
	var books: Dictionary = book_cards()
	var next: Dictionary = state.duplicate(true)
	if not next.has(OWNED): next[OWNED] = {}
	for request: Dictionary in requests:
		var card_id: int = int(request.card_id)
		var extra: int = spare(card_id, next, books)
		if extra != int(request.expected_spare) - _taken(requests, request) or int(request.quantity) > extra: return _fail("중복 스킬 카드 수량이 바뀌었습니다 · 다시 확인하세요")
		var left: int = copies(card_id, next) - int(request.quantity)
		if left <= 0: next[OWNED].erase(str(card_id))
		else: next[OWNED][str(card_id)] = left
	return {"ok":true, "reason":"", "state":next}

## Copies of the same card taken by earlier requests of `requests`.
static func _taken(requests: Array, until: Dictionary) -> int:
	var total: int = 0
	for request: Dictionary in requests:
		if request == until: break
		if int(request.card_id) == int(until.card_id): total += int(request.quantity)
	return total

func _new_token(fingerprint: Dictionary) -> String:
	var token: String = Crypto.new().generate_random_bytes(16).hex_encode()
	_quotes.clear()
	_quotes[token] = fingerprint
	return token

func _base_problem() -> String:
	if world == null: return "게임 연결 전"
	if not problem.is_empty(): return "스킬 카드 저장을 읽지 못해 막았습니다: " + problem
	if SOURCE.identity().is_empty(): return "원본 523 정의가 설치되지 않았습니다"
	return ""

## --- synthesis ---------------------------------------------------------------

func _merge_plan(grade_id: int, selection: Dictionary, fixed: bool = false) -> Dictionary:
	var issue: String = _base_problem()
	if not issue.is_empty(): return _fail(issue)
	var rule: Dictionary = fixed_merge_rule(grade_id) if fixed else merge_rule(grade_id)
	if rule.is_empty(): return _fail("이 등급은 스킬 카드 합성 대상이 아닙니다 (원본 표)")
	var target: int = int(rule.SuccessGradeID)
	var amount: int = int(rule.SourceAmount)
	var probability: int = PROBABILITY_SCALE if fixed else int(rule.SuccessProbability)
	var pool: Array = merge_candidates(target)
	var info: Dictionary = {"grade_id":grade_id, "grade":grade_name(grade_id), "target_grade_id":target, "target_grade":grade_name(target), "source_amount":amount,
		"probability":probability, "probability_percent":float(probability) * 100.0 / PROBABILITY_SCALE, "fail_reward":rule.get("OnFailReward") == true,
		"candidates":pool, "candidate_count":pool.size(), "owned_count":0, "fixed":fixed}
	for entry: Dictionary in materials(grade_id):
		if not bool(entry.locked): info.owned_count = int(info.owned_count) + int(entry.remaining)
	if not fixed and rule.get("OnFailReward") != false: return _fail("원본 실패 보상 규칙은 지원하지 않습니다", info)
	if pool.is_empty(): return _fail("내 직업이 받을 수 있는 %s 스킬 카드가 없습니다" % str(info.target_grade), info)
	var picked: Dictionary = _select(selection, grade_id, amount, true)
	if not bool(picked.get("ok", false)): return _fail(str(picked.reason), info)
	info.merge({"ok":true, "reason":"", "materials":picked.materials, "requests":picked.requests}, true)
	return info

## Quote a synthesis of `grade_id` skill cards. `selection` = {physical_id: quantity}
## (empty: the first usable books). {ok, reason, token, grade_id, grade, target_grade_id,
## target_grade, source_amount, probability (of 1,000,000), probability_percent, candidates,
## candidate_count, owned_count, materials[...]}
func merge_quote(grade_id: int, selection: Dictionary = {}, fixed: bool = false) -> Dictionary:
	var plan: Dictionary = _merge_plan(grade_id, selection, fixed)
	if not bool(plan.get("ok", false)): return plan
	plan["token"] = _new_token({"kind":"merge", "grade_id":grade_id, "requests":plan.requests, "revision":revision, "fixed":fixed})
	return _merge_display(plan)

## A repaint or automatic material selection must leave a pending review
## token valid. The actual confirm action still creates a fresh quote.
func merge_preview(grade_id: int, selection: Dictionary = {}, fixed: bool = false) -> Dictionary:
	return _merge_display(_merge_plan(grade_id, selection, fixed))

static func _merge_display(plan: Dictionary) -> Dictionary:
	var shown: Dictionary = plan.duplicate()
	shown.erase("requests")
	return shown

## {ok, reason, saved, success, result{card_id,name,item_class_id,item}|{}, consumed}
func merge_execute(token: String) -> Dictionary:
	var held: Dictionary = _quotes.get(token, {})
	if held.is_empty() or held.get("kind") != "merge": return _fail("견적이 없거나 만료되었습니다 · 다시 확인하세요")
	var selection: Dictionary = {}
	for request: Dictionary in held.requests: selection[str(request.physical_id)] = int(request.quantity)
	var plan: Dictionary = _merge_plan(int(held.grade_id), selection, bool(held.get("fixed", false)))
	_quotes.erase(token)
	if not bool(plan.get("ok", false)): return plan
	if plan.requests != held.requests or int(held.revision) != revision: return _fail("재료가 바뀌었습니다 · 다시 확인하세요")
	var paid: Dictionary = _debit(plan.requests)
	if not bool(paid.get("ok", false)): return _fail(str(paid.reason))
	var roll_before: int = rng.state
	var state_before: Dictionary = state.duplicate(true)
	var success: bool = rng.randi_range(0, PROBABILITY_SCALE - 1) < int(plan.probability)
	var payload: Dictionary = {}
	var result: Dictionary = {}
	var staged: Dictionary = {}
	state = paid.state
	revision += 1
	if success:
		var pool: Array = plan.candidates
		var chosen: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var card_id: int = int(chosen.card_id)
		staged = stage_cards([card_id])
		if not bool(staged.get("ok", false)):
			state = state_before; revision += 1
			rng.state = roll_before
			return _fail(str(staged.reason) + " · 재료 보존")
		if staged.has("original_skill_state"): payload["original_skill_state"] = staged.original_skill_state
		result = (staged.results[0] as Dictionary).duplicate()
		result.merge({"card_id":card_id, "name":str(chosen.name), "item_class_id":int(chosen.item_class_id), "item":"", "physical_id":"", "spell_class_id":int(SOURCE.row("BuffCard",card_id).get("SpellClassID",0))}, true)
	elif world.get("tj_coupons") != null:
		var tj: Object = world.tj_coupons.core
		var history := TJ_SKILL.stage_failure(world,tj,plan)
		if history.is_empty():
			state = state_before; revision += 1
			rng.state = roll_before
			return _fail("스킬 합성 이력을 기록할 수 없습니다 · 재료 보존")
		payload[tj.KEY] = history
	var saved: Error = world.call("_save_game", true, payload)
	if saved != OK:
		state = state_before; revision += 1
		rng.state = roll_before
		return _fail("합성 저장 실패 · 재료를 그대로 두었습니다")
	if payload.has("tj_coupons523"): world.tj_coupons.core.import_state(payload.tj_coupons523)
	_commit_world(payload)
	if success: finish_cards(staged)
	var message: String = ("스킬 카드 합성 성공 · %s" % str(result.name)) if success else ("스킬 카드 합성 실패 · %s %d장 소멸" % [str(plan.grade), int(plan.source_amount)])
	_log(message)
	return {"ok":true, "reason":"", "saved":true, "success":success, "result":result, "consumed":int(plan.source_amount), "grade_id":int(plan.grade_id), "target_grade_id":int(plan.target_grade_id), "message":message, "fixed":bool(plan.fixed)}

## --- reroll (다시 뽑기) — TWILIGHT 근사 -----------------------------------------
## 사용자 지시 2026-11-16 11:40 "근사치로 다 넣어": the deck-41 BuffCardRuleSwap /
## Cost rows (영웅 5회 900~9900, 전설 5회 9900~49900 다이아; 신화 Activate=false)
## are applied to an unused skill book (the card). The table has no class rule:
## the result is drawn uniformly from same-grade deck-41 IsSwapOut cards the
## CURRENT CLASS can learn and that have a book item — the same class rule the
## user chose for synthesis (merge_candidates). The swap is immediate: one book
## is debited and the result book is issued in the same save (skill books have
## no permanent copy to hold a pending result on). Count = per card, no reset.
const DIAMOND := "다이아"
const GEM_CURRENCY_ID := 4
const APPROX_REROLL := true

func swap_rule(grade_id: int) -> Dictionary:
	var found: Array = []
	for row: Dictionary in SOURCE.rows("BuffCardRuleSwap"):
		if int(row.get("BuffCardDeckID",-1)) == DECK and int(row.get("GradeID",-1)) == grade_id and row.get("Activate") == true and _admitted(row.get("ServerLimitSetID",0)): found.append(row)
	return found[0] if found.size() == 1 else {}

func swap_cost(grade_id: int, count: int) -> Dictionary:
	for row: Dictionary in SOURCE.rows("BuffCardRuleSwapCost"):
		if int(row.get("BuffCardDeckID",-1)) == DECK and int(row.get("GradeID",-1)) == grade_id and int(row.get("SwapCount",-1)) == count: return row
	return {}

func swap_count(card_id: int) -> int:
	return int(state.get("swaps", {}).get(str(card_id), 0))

func swap_candidates(grade_id: int, exclude: int) -> Array:
	var result: Array = []
	for entry: Dictionary in merge_candidates(grade_id):
		if int(entry.card_id) == exclude: continue
		var raw: Dictionary = card(int(entry.card_id))
		if raw.get("IsNoSwapOut") != false or SOURCE.row("BuffCardSourceView", int(raw.ID)).get("IsSwapOut") != true: continue
		result.append(entry)
	return result

func _swap_plan(physical_id: String) -> Dictionary:
	var issue: String = _base_problem()
	if not issue.is_empty(): return _fail(issue)
	if not APPROX_REROLL: return _fail("스킬 카드 다시 뽑기 규칙 미구현")
	var material: Dictionary = {}
	for entry: Dictionary in materials():
		if str(entry.physical_id) == physical_id: material = entry
	if material.is_empty(): return _fail("다시 뽑을 중복 스킬 카드가 없습니다")
	if bool(material.locked): return _fail("잠긴 스킬 카드는 다시 뽑을 수 없습니다")
	var card_id: int = int(material.card_id); var grade_id: int = int(material.grade_id)
	var rule: Dictionary = swap_rule(grade_id)
	if rule.is_empty(): return _fail("이 등급은 다시 뽑기 대상이 아닙니다 (원본 표)")
	var used: int = swap_count(card_id)
	var info: Dictionary = {"physical_id":physical_id, "card_id":card_id, "name":str(material.card_name), "grade":str(material.grade), "grade_id":grade_id,
		"used":used, "max":int(rule.MaxSwapCount), "remaining":maxi(0, int(rule.MaxSwapCount) - used), "diamonds":maxi(0, int(world.inventory.get(DIAMOND, 0))), "approximation":"TWILIGHT_SKILL_CARD_REROLL_CURRENT_CLASS"}
	if used >= int(rule.MaxSwapCount): return _fail("다시 뽑기 최대 횟수(%d회)를 모두 썼습니다" % int(rule.MaxSwapCount), info)
	var cost: Dictionary = swap_cost(grade_id, used + 1)
	if cost.is_empty() or int(cost.get("CurrencyID",-1)) != GEM_CURRENCY_ID: return _fail("원본 비용 표에 %d회째 다이아 비용이 없습니다" % (used + 1), info)
	var pool: Array = swap_candidates(grade_id, card_id)
	info.merge({"cost":{"currency":DIAMOND, "amount":int(cost.Cost)}, "candidates":pool, "candidate_count":pool.size(), "swap_count":used + 1}, true)
	if pool.is_empty(): return _fail("내 직업이 받을 수 있는 같은 등급 스킬 카드가 없습니다", info)
	if int(info.diamonds) < int(cost.Cost): return _fail("다이아가 부족합니다 (필요 %d · 보유 %d)" % [int(cost.Cost), int(info.diamonds)], info)
	info.merge({"ok":true, "reason":"", "requests":[{"physical_id":physical_id, "card_id":card_id, "quantity":1, "expected_spare":int(material.remaining)}]}, true)
	return info

## {ok, reason, token, card_id, name, grade, used, max, remaining, cost{currency,amount}, diamonds, candidates, candidate_count}
func swap_quote(physical_id: String) -> Dictionary:
	var plan: Dictionary = _swap_plan(physical_id)
	if not bool(plan.get("ok", false)): return plan
	var shown: Dictionary = plan.duplicate(true)
	shown.erase("requests")
	shown["token"] = _new_token({"kind":"swap", "physical_id":physical_id, "requests":plan.requests, "revision":revision, "count":int(plan.used), "cost":int(plan.cost.amount)})
	return shown

## {ok, reason, saved, from{card_id,name}, result{card_id,name,item_class_id,item}, cost, swap_count}
func swap_execute(token: String) -> Dictionary:
	var held: Dictionary = _quotes.get(token, {})
	if held.is_empty() or held.get("kind") != "swap": return _fail("견적이 없거나 만료되었습니다 · 다시 확인하세요")
	_quotes.erase(token)
	var plan: Dictionary = _swap_plan(str(held.physical_id))
	if not bool(plan.get("ok", false)): return plan
	if plan.requests != held.requests or int(held.revision) != revision or int(held.count) != int(plan.used) or int(held.cost) != int(plan.cost.amount): return _fail("스킬 카드·횟수가 바뀌었습니다 · 다시 확인하세요")
	var paid: Dictionary = _debit(plan.requests)
	if not bool(paid.get("ok", false)): return _fail(str(paid.reason))
	var roll_before: int = rng.state
	var pool: Array = plan.candidates
	var chosen: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	var payload: Dictionary = {"inventory":world.inventory.duplicate(true)}
	payload.inventory[DIAMOND] = int(payload.inventory.get(DIAMOND, 0)) - int(plan.cost.amount)
	if int(payload.inventory[DIAMOND]) <= 0: payload.inventory.erase(DIAMOND)
	var state_before: Dictionary = state.duplicate(true)
	state = paid.state
	if not state.has("swaps"): state["swaps"] = {}
	state.swaps[str(plan.card_id)] = int(plan.used) + 1
	revision += 1
	var staged: Dictionary = stage_cards([int(chosen.card_id)])
	if not bool(staged.get("ok", false)):
		state = state_before; revision += 1
		rng.state = roll_before
		return _fail(str(staged.reason) + " · 스킬 카드 보존")
	if staged.has("original_skill_state"): payload["original_skill_state"] = staged.original_skill_state
	if world.call("_save_game", true, payload) != OK:
		state = state_before; revision += 1
		rng.state = roll_before
		return _fail("다시 뽑기 저장 실패 · 스킬 카드와 다이아를 그대로 두었습니다")
	_commit_world(payload)
	finish_cards(staged)
	var message: String = "스킬 카드 다시 뽑기 · %s → %s (다이아 %d · TWILIGHT 근사)" % [str(plan.name), str(chosen.name), int(plan.cost.amount)]
	_log(message)
	return {"ok":true, "reason":"", "saved":true, "from":{"card_id":int(plan.card_id), "name":str(plan.name)}, "result":{"card_id":int(chosen.card_id), "name":str(chosen.name), "item_class_id":int(chosen.item_class_id), "item":"", "new":bool(staged.results[0].new)}, "cost":plan.cost, "swap_count":int(plan.used) + 1, "message":message}

## --- enhancement -------------------------------------------------------------

func _levelup_plan(card_id: int, feed: Dictionary, attempt: bool) -> Dictionary:
	var issue: String = _base_problem()
	if not issue.is_empty(): return _fail(issue)
	var raw: Dictionary = card(card_id)
	if raw.is_empty(): return _fail("스킬 카드 정의를 찾을 수 없습니다")
	if not _in_deck(card_id): return _fail("배운 스킬 카드만 강화할 수 있습니다")
	var stage: int = level(card_id)
	var row: Dictionary = levelup_row(card_id, stage)
	var info: Dictionary = {"card_id":card_id, "name":card_name(card_id), "grade_id":int(raw.GradeID), "grade":grade_name(int(raw.GradeID)), "level":stage, "max_level":max_stage(card_id),
		"exp":experience(card_id), "stage_descriptions":stage_descriptions(card_id)}
	if row.is_empty(): return _fail("최고 강화 단계입니다" if max_stage(card_id) > 0 else "이 스킬 카드는 강화 대상이 아닙니다 (원본 표)", info)
	var required: int = int(row.RequiredExperience)
	var probability: int = levelup_probability(int(row.ID))
	if probability < 0 or probability > PROBABILITY_SCALE: return _fail("원본 강화 확률 행을 찾을 수 없습니다", info)
	var feed_exp: int = 0
	var feed_cost: int = 0
	var picked: Dictionary = {"ok":true, "requests":[], "materials":[], "count":0}
	if not feed.is_empty():
		picked = _select(feed, -1, 0, false)
		if not bool(picked.get("ok", false)): return _fail(str(picked.reason), info)
		for material: Dictionary in picked.materials:
			var source: Dictionary = card(int(material.card_id))
			if not feed_allowed(int(raw.GradeID), int(source.get("GradeID", -1))): return _fail("같은 등급 스킬 카드만 먹일 수 있습니다", info)
			var gives: Dictionary = feed_row(int(material.card_id))
			if gives.is_empty(): return _fail("%s는 경험치를 주지 않는 카드입니다 (원본 표)" % str(material.card_name), info)
			feed_exp += int(gives.Experience) * int(material.quantity)
			feed_cost += int(gives.Cost) * int(material.quantity)
	var before: int = experience(card_id)
	var filled: int = mini(required, before + feed_exp)
	var can_try: bool = filled >= required
	var try_cost: int = int(row.Cost) if attempt and can_try else 0
	info.merge({"levelup_id":int(row.ID), "required_exp":required, "failure_exp":int(row.FailureExperience), "probability":probability, "probability_percent":float(probability) * 100.0 / PROBABILITY_SCALE,
		"feed_exp":feed_exp, "exp_after_feed":filled, "wasted_exp":maxi(0, before + feed_exp - required), "materials":picked.materials, "requests":picked.requests,
		"feed_cost":feed_cost, "attempt":attempt and can_try, "attempt_cost":int(row.Cost), "cost":{"currency":"아데나", "amount":feed_cost + try_cost}, "gold":int(world.gold)}, true)
	if feed.is_empty() and not attempt: return _fail("먹일 카드나 강화 시도를 고르세요", info)
	if attempt and not can_try: return _fail("경험치가 부족합니다 (%d / %d)" % [filled, required], info) if feed.is_empty() else _fail("먹인 뒤에도 경험치가 부족합니다 (%d / %d)" % [filled, required], info)
	if int(world.gold) < feed_cost + try_cost: return _fail("아데나가 부족합니다 (필요 %d)" % (feed_cost + try_cost), info)
	info["ok"] = true
	info["reason"] = ""
	return info

## Quote feeding `feed` = {physical_id: quantity} same-grade books into a learned
## card and/or one enhancement attempt. {ok, reason, token, card_id, name, grade, level, max_level,
## exp, required_exp, failure_exp, probability, probability_percent, feed_exp, exp_after_feed,
## wasted_exp, materials, feed_cost, attempt, attempt_cost, cost{currency:"아데나",amount}, gold,
## stage_descriptions{1..4}}
func levelup_quote(card_id: int, feed: Dictionary = {}, attempt: bool = true) -> Dictionary:
	var plan: Dictionary = _levelup_plan(card_id, feed, attempt)
	if not bool(plan.get("ok", false)): return plan
	var shown: Dictionary = plan.duplicate(true)
	shown.erase("requests")
	shown["token"] = _new_token({"kind":"levelup", "card_id":card_id, "feed":feed.duplicate(true), "attempt":attempt, "requests":plan.requests, "cost":plan.cost.amount, "level":plan.level, "exp":plan.exp, "revision":revision})
	return shown

## {ok, reason, saved, attempted, success, level, exp, cost, message}
func levelup_execute(token: String) -> Dictionary:
	var held: Dictionary = _quotes.get(token, {})
	if held.is_empty() or held.get("kind") != "levelup": return _fail("견적이 없거나 만료되었습니다 · 다시 확인하세요")
	_quotes.erase(token)
	var plan: Dictionary = _levelup_plan(int(held.card_id), held.feed, bool(held.attempt))
	if not bool(plan.get("ok", false)): return plan
	if plan.requests != held.requests or int(plan.cost.amount) != int(held.cost) or int(plan.level) != int(held.level) or int(plan.exp) != int(held.exp) or int(held.revision) != revision: return _fail("재료·단계·아데나가 바뀌었습니다 · 다시 확인하세요")
	var payload: Dictionary = {}
	var before: Dictionary = state.duplicate(true)
	if not (plan.requests as Array).is_empty():
		var paid: Dictionary = _debit(plan.requests)
		if not bool(paid.get("ok", false)): return _fail(str(paid.reason))
		state = paid.state
	payload["gold"] = int(world.gold) - int(plan.cost.amount)
	var key: String = str(int(plan.card_id))
	var roll_before: int = rng.state
	var stage: int = int(plan.level)
	var exp_value: int = int(plan.exp_after_feed)
	var success: bool = false
	if bool(plan.attempt):
		success = rng.randi_range(0, PROBABILITY_SCALE - 1) < int(plan.probability)
		if success:
			stage += 1
			exp_value = 0
		else:
			exp_value = mini(int(plan.required_exp), int(plan.failure_exp))
	state.cards[key] = {"level":stage, "exp":exp_value}
	revision += 1
	var saved: Error = world.call("_save_game", true, payload)
	if saved != OK:
		state = before
		rng.state = roll_before
		revision += 1
		return _fail("강화 저장 실패 · 재료·아데나·단계를 그대로 두었습니다")
	_commit_world(payload)
	_refresh_skills()
	var message: String
	if not bool(plan.attempt): message = "스킬 카드 경험치 +%d · %s (%d / %d)" % [int(plan.feed_exp), str(plan.name), exp_value, int(plan.required_exp)]
	elif success: message = "스킬 카드 강화 성공 · %s %d단계" % [str(plan.name), stage]
	else: message = "스킬 카드 강화 실패 · %s %d단계 유지 · 경험치 %d" % [str(plan.name), stage, exp_value]
	_log(message)
	return {"ok":true, "reason":"", "saved":true, "card_id":int(plan.card_id), "attempted":bool(plan.attempt), "success":success, "level":stage, "exp":exp_value,
		"cost":plan.cost, "consumed":int((plan.materials as Array).reduce(func(sum: int, entry: Dictionary) -> int: return sum + int(entry.quantity), 0)), "message":message}

## --- helpers -----------------------------------------------------------------

func _commit_world(payload: Dictionary) -> void:
	if payload.has("inventory"): world.inventory = payload.inventory
	if payload.has("item_instances"): world.item_instances = payload.item_instances
	if payload.has("gold"): world.gold = int(payload.gold)
	if payload.has("consumable_state"): world.consumable_service.import_state(payload.consumable_state)
	var deferred: Variant = world.get("deferred_save")
	if deferred != null and deferred.has_method("cancel"): deferred.cancel()
	var hud: Variant = world.get("hud")
	if hud != null and is_instance_valid(hud) and hud.has_method("refresh_inventory"): hud.refresh_inventory(world.inventory)
	if world.has_method("_update_hud"): world.call("_update_hud")

func _refresh_skills() -> void:
	if world.has_method("_refresh_speed_modifiers"): world.call("_refresh_speed_modifiers")

func _log(message: String) -> void:
	var hud: Variant = world.get("hud")
	if hud != null and is_instance_valid(hud) and hud.has_method("append_log"): hud.append_log(message)
