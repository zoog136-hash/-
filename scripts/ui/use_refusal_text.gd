extends RefCounted
## Player wording for a refused skill or item use.
##
## Phone report 2026-11-30: a skill whose material was missing showed
## "정확한 원문 스킬 재료 소지 개체·잔량 부족 · 기존 비용 보존" (an owner's
## internal reason) on the screen. A refusal now shows the original 523
## client sentence: a missing material names it with the original
## UITextData_Korean 45721 "%param%(이)(가) 부족합니다."; other refusals use
## the matching UIErrorTextData_Korean sentence (MP/HP 부족, 쿨 타임, 필요 장비,
## 레벨, 무게, 소지품 공간 …), and an internal reason with no closer sentence
## becomes the original "시전 할 수 없는 스펠입니다." (skill) or "해당 아이템을
## 사용할 수 없습니다." (item). Short player sentences stay as they are.
## Every build (debug included: the phone runs the project in the editor).
## The owners keep their internal reasons for logs and tests.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const ERROR_TABLE := "UIErrorTextData_Korean"
const TEXT_TABLE := "UITextData_Korean"

## [original table, ID, the same sentence when the definition archive is absent]
const SHORTAGE := [TEXT_TABLE, 45721, "%param%(이)(가) 부족합니다."]
const LOCKED := [TEXT_TABLE, 42121, "{0} 아이템이 잠겨있어 진행 되지 않습니다. 잠금을 풀고 재시도 해주세요."]
const SKILL_MATERIAL := [ERROR_TABLE, 1541, "마법재료가 부족합니다."]
const ITEM_MATERIAL := [ERROR_TABLE, 441, "아이템 사용에 필요한 재료가 부족합니다."]
const ITEM_COUNT := [ERROR_TABLE, 421, "사용할 아이템 개수가 부족합니다."]
const HP := [ERROR_TABLE, 1451, "HP가 부족합니다."]
const MP := [ERROR_TABLE, 1461, "MP가 부족합니다."]
const COST := [ERROR_TABLE, 681, "비용이 부족합니다."]
## A scroll / teleport arrival whose screen was not ready in time (the
## controller keeps the current Land and the cost: "도착 화면 준비 시간이
## 초과되었습니다. 현재 지역과 비용을 보존했습니다."). Not a cost shortage.
const TELEPORT_TIMEOUT := [ERROR_TABLE, 18192, "텔레포트 시간이 초과되었습니다."]
const ADENA := [ERROR_TABLE, 431, "아데나가 부족합니다."]
const SKILL_COOLDOWN := [ERROR_TABLE, 17531, "스킬 쿨 타임 중이라 사용할 수 없습니다."]
## {0}: whole seconds left.
const SKILL_COOLDOWN_LEFT := [ERROR_TABLE, 28288, "스킬 재사용 시간까지 {0}초 남았습니다."]
const ITEM_COOLDOWN := [ERROR_TABLE, 671, "재사용 대기 시간입니다. 다시 시도해주세요."]
const SPELL_STATE := [ERROR_TABLE, 1391, "마법을 사용할 수 없는 상태입니다."]
const ITEM_STATE := [ERROR_TABLE, 16482, "디버프 등에 의해 아이템을 사용할 수 없습니다."]
const EQUIPMENT := [ERROR_TABLE, 1471, "필요 장비를 착용하지 않았습니다."]
const PREREQUISITE := [ERROR_TABLE, 1571, "선행 스킬을 습득하지 않아 사용할 수 없습니다."]
const LEVEL := [ERROR_TABLE, 571, "레벨이 부족하여 사용할 수 없습니다."]
## An item whose ItemClass names other classes (patch523_item_use: "원본 사용
## 직업 조건에 맞지 않습니다"): the original class restriction sentence.
const CLASS_LEVEL := [ERROR_TABLE, 361, "사용할 수 있는 클래스나 레벨이 아닙니다."]
const WEIGHT := [ERROR_TABLE, 471, "무거워서 사용할 수 없습니다."]
const BAG_SPACE := [ERROR_TABLE, 982, "소지품 공간이 부족합니다. 슬롯 확장 및 정리 후 다시 시도해주세요."]
const RANGE := [ERROR_TABLE, 1431, "사정거리가 부족합니다."]
const TARGET := [ERROR_TABLE, 17541, "사용이 불가능한 대상입니다."]
const SPELL := [ERROR_TABLE, 531, "시전 할 수 없는 스펠입니다."]
const ITEM := [ERROR_TABLE, 451, "해당 아이템을 사용할 수 없습니다."]
## ErrorMessage ProtocolID 154 ErrorCode 21: a learned skill of another spirit school.
const ELEMENT := [ERROR_TABLE, 25078, "속성이 맞지않아 스킬을 사용할 수 없습니다."]

## Exact internal skill admission reasons (skill_service.ready / cost_reason).
const SKILL_EXACT := {
	"재사용 대기 중": SKILL_COOLDOWN, "MP 부족": MP, "HP 부족": HP,
	"상태이상으로 사용 불가": SPELL_STATE, "자체 동빙 또는 차징 중": SPELL_STATE,
	"원본 이동 효과 진행 중": SPELL_STATE, "시전 중": SPELL_STATE, "사망 상태": SPELL_STATE,
	"미습득 또는 직업 제한": SPELL, "패시브 기술": SPELL,
	"속성 계열 또는 사용 무기 제한": EQUIPMENT, "속성 계열 제한": ELEMENT,
}
## Words that only an owner's internal reason uses (custody, proofs, save
## protection, provenance). A sentence with none of them is player text.
const DEVELOPER_WORDS: Array[String] = ["원문", "원본", "보존", "정체", "증명", "개체", "장부", "견적", "불일치",
	"미지원", "미연결", "연결 대기", "저장 실패", "저장 결과", "저장 보호", "보호 중", "추정", "근사", "소유", "물리",
	"공동", "후보", "미충족", "확인 필요", "TWILIGHT", "receipt", "owner", "보류", "미확정", "계약", "소비자",
	"바인딩", "투영", "실물", "입력 확인", "조건 확인", "대기열", "형식", "정의", "요청", "연결 필요", "차감", "규칙 변경", "자료", "잔량",
	"부분 수량", "선택 경로"]
## A refusal (not a success line that happens to carry a provenance word).
const REFUSAL_WORDS: Array[String] = ["보존", "불가", "실패", "부족", "필요", "미충족", "없", "대기", "불일치",
	"미연결", "금지", "확인", "보류", "보호", "거절", "제한", "않", "못", "변경", "중지", "초과", "미지원", "아닙니다",
	"누락", "미설치", "해야", "바뀌었", "선택하세요", "지정하세요"]
## Provenance words a readable line loses ("원본 물리 개체 3개" -> "3개").
const SCRUB := [["원문 ", ""], ["원본 ", ""], ["물리 ", ""], ["실제 ", ""], ["TWILIGHT ", ""], ["개체를", "아이템을"], ["개체의", "아이템의"], ["개체로", "아이템으로"], ["개체는", "아이템은"], ["개체가", "아이템이"], ["개체와", "아이템과"], ["개체", "아이템"]]

## "이미 같은 효과가 적용 중입니다 · 아이템 보존": the owner's note that nothing
## was spent follows a sentence the player can read.
const KEPT_NOTE := "^(.+(?:니다|세요))\\.?\\s*·\\s*[^·]*보존$"
## Checks of the owner's own records say nothing to a player.
const RECORD_WORDS: Array[String] = ["확인", "실패", "오류", "손상"]

static var _texts: Dictionary = {}
static var _kept: RegEx = null
static var _need: RegEx = null
static var _level: RegEx = null

static func original(entry: Array) -> String:
	var key: String = "%s#%d" % [entry[0], int(entry[1])]
	if _texts.has(key): return str(_texts[key])
	var text: String = ""
	if not SOURCE.not_installed():
		text = str(SOURCE.row(str(entry[0]), int(entry[1])).get("Description", "")).strip_edges()
	if text.is_empty(): text = str(entry[2])
	_texts[key] = text
	return text

static func reset() -> void:
	_texts.clear()

## "마력의 돌이(가) 부족합니다." with the particle of the original name.
static func material(name: String) -> String:
	var plain: String = IDENTITY.plain_text(name).replace(" (각인)", "").strip_edges()
	if plain.is_empty(): return original(SKILL_MATERIAL)
	return IDENTITY.particles(original(SHORTAGE).replace("%param%", plain), plain)

## A material that is there, but behind the bag's lock.
static func locked(name: String) -> String:
	return original(LOCKED).replace("{0}", IDENTITY.plain_text(name).replace(" (각인)", "").strip_edges())

static func says_locked(text: String) -> bool:
	return text.ends_with(original(LOCKED).get_slice("{0}", 1))

static func developer(text: String) -> bool:
	text = text.replace("결정체", "") # 흑마법 결정체, 에테르 결정체 are materials, not an owner's "정체"
	if IDENTITY.developer_wording(text): return true
	for word: String in DEVELOPER_WORDS:
		if text.contains(word): return true
	return false

static func refusal(text: String) -> bool:
	for word: String in REFUSAL_WORDS:
		if text.contains(word): return true
	return false

## A cooldown whose owner knows the seconds left.
static func cooldown_left(seconds: float) -> String:
	return original(SKILL_COOLDOWN_LEFT).replace("{0}", str(ceili(seconds)))

## A refused skill cast (quick slot, 스킬 사용).
static func skill(reason: String) -> String:
	return _player(reason, "skill")

## A refused bag / quick slot item use.
static func item(reason: String) -> String:
	return _player(reason, "item")

## A message shown while a skill cast or an item use runs: refusals become
## the player wording, a success line only loses its provenance words.
static func scoped(text: String, kind: String) -> String:
	var value: String = text.strip_edges()
	if value.is_empty() or value.contains("\n"): return text
	if _shortage_name(value) != "" or (kind == "skill" and SKILL_EXACT.has(value)) or _level_match(value): return _player(value, kind)
	# The class restriction reads the same from the bag and the quick slot.
	if kind == "item" and value.contains("직업") and refusal(value): return _player(value, kind)
	if not developer(value): return text
	if not _kept_sentence(value).is_empty(): return _player(value, kind)
	# A line that reads well once its provenance words go stays (a success
	# line, or a refusal that already says what to do).
	var shown: String = _scrub(preload("res://scripts/ui/release_text.gd").line(value, false))
	if not shown.is_empty() and not developer(shown): return shown
	if refusal(value): return _player(value, kind)
	return shown if not shown.is_empty() else text

static func _scrub(text: String) -> String:
	var value: String = text
	for pair: Array in SCRUB: value = value.replace(str(pair[0]), str(pair[1]))
	return value.strip_edges()

static func _shortage_name(text: String) -> String:
	if _need == null: _need = RegEx.create_from_string("^(.+?) ?(\\d+)개 필요$")
	var found: RegExMatch = _need.search(text)
	return found.get_string(1).strip_edges() if found != null else ""

static func _level_match(text: String) -> bool:
	if _level == null: _level = RegEx.create_from_string("^Lv\\.?\\s?\\d+ 필요$")
	return _level.search(text) != null

static func _player(reason: String, kind: String) -> String:
	var text: String = reason.strip_edges()
	if text.is_empty(): return reason
	var name: String = _shortage_name(text)
	if not name.is_empty() and not developer(name): return material(name)
	if kind == "skill" and SKILL_EXACT.has(text): return original(SKILL_EXACT[text])
	if _level_match(text): return original(LEVEL)
	if not developer(text): return reason
	var closest: Array = _closest(text, kind)
	# The owner's own sentence says more than the general refusal.
	var said: String = _kept_sentence(text) if closest in [SPELL, ITEM] else ""
	return said if not said.is_empty() else original(closest)

## The readable sentence before a "… 보존" note, or "" when there is none.
static func _kept_sentence(text: String) -> String:
	if _kept == null: _kept = RegEx.create_from_string(KEPT_NOTE)
	var found: RegExMatch = _kept.search(text)
	if found == null: return ""
	var said: String = found.get_string(1).strip_edges()
	if developer(said): return ""
	for word: String in RECORD_WORDS:
		if said.contains(word): return ""
	return said

static func _closest(text: String, kind: String) -> Array:
	# "저장 실패 · 재료와 …를 변경하지 않았습니다" lacks no material.
	if text.begins_with("저장 실패"): return SPELL if kind == "skill" else ITEM
	# Before "비용": a timed-out arrival says it kept the cost, it did not lack it.
	if text.contains("초과") and (text.contains("도착") or text.contains("텔레포트") or text.contains("순간이동")): return TELEPORT_TIMEOUT
	if text.contains("재료"): return SKILL_MATERIAL if kind == "skill" else ITEM_MATERIAL
	if text.contains("재사용") or text.contains("쿨"): return SKILL_COOLDOWN if kind == "skill" else ITEM_COOLDOWN
	if text.contains("MP") and (text.contains("부족") or text.contains("미충족") or text.contains("비용")): return MP
	if text.contains("HP") and (text.contains("부족") or text.contains("미충족") or text.contains("비용")): return HP
	if text.contains("아데나"): return ADENA
	if text.contains("무게"): return WEIGHT
	if text.contains("공간") or text.contains("가방이 가득") or text.contains("슬롯 부족"): return BAG_SPACE
	if kind == "item" and text.contains("직업"): return CLASS_LEVEL
	if text.contains("레벨"): return LEVEL
	if text.contains("선행"): return PREREQUISITE
	if kind == "skill" and (text.contains("무기") or text.contains("장비")): return EQUIPMENT
	if text.contains("무기를 장착해야"): return EQUIPMENT
	if text.contains("사거리") or text.contains("사정거리"): return RANGE
	if text.contains("대상"): return TARGET
	if text.contains("상태이상") or text.contains("기절") or text.contains("침묵") or text.contains("동빙"): return SPELL_STATE if kind == "skill" else ITEM_STATE
	if text.contains("탄약") or text.contains("화살") or text.contains("총알"): return SKILL_MATERIAL if kind == "skill" else ITEM_COUNT
	if text.contains("비용"): return COST
	if text.contains("수량") or text.contains("잔량"): return ITEM_COUNT if kind == "item" else SKILL_MATERIAL
	return SPELL if kind == "skill" else ITEM
