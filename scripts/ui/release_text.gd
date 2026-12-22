extends RefCounted
## Release (phone) screens: developer wording left in the text of older
## TWILIGHT panels (settings sections, workspace windows) is filtered once the
## panel is built. Labels use IDENTITY.screen_note (version tag dropped, a
## developer note hidden); buttons keep their action and only lose version
## tags. Debug and twilight_dev_ui builds are untouched.
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")

static func scrub(root: Node, developer: bool = FLAGS.developer_ui()) -> int:
	if developer or root == null or not is_instance_valid(root): return 0
	var changed: int = 0
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Label or node is RichTextLabel:
			var text: String = node.text
			if not text.is_empty():
				# Line by line: a detail keeps its needed lines (2026-11-29).
				var shown: String = body(text, false) if text.contains("\n") else line(text, false)
				if shown != text:
					node.text = shown
					if shown.is_empty(): node.visible = false
					changed += 1
		elif node is Button:
			var label: String = node.text
			if not label.is_empty():
				var stripped: String = line(label, false)
				if stripped != label and not stripped.is_empty():
					node.text = stripped
					changed += 1
		if node is Control and not (node as Control).tooltip_text.is_empty():
			var tip: String = body((node as Control).tooltip_text, false)
			if tip != (node as Control).tooltip_text:
				(node as Control).tooltip_text = tip
				changed += 1
		for child: Node in node.get_children(): pending.append(child)
	return changed

## Release words removed inside a sentence that stays (a cost or a rule the
## player needs): "TWILIGHT 추가 비용 500 아데나" -> "추가 비용 500 아데나".
const INLINE_WORDS: Array[String] = [" (TWILIGHT 근사)", "(TWILIGHT 근사)", "TWILIGHT 설계: ", "TWILIGHT 자체 ", "TWILIGHT ", "원본 "]
## A line still naming how a value was decided (estimates, policies) is a
## developer note on release screens and is dropped.
const NOTE_WORDS: Array[String] = ["추정", "근사", "정책", "우선하"]
## 2026-11-29 (skill details showed "TWILIGHT 추정"): a " · " part of a line
## that only says how a value was decided is dropped and the rest of the line
## (damage, cost, cooldown) stays: "액티브 · 원본 523 수치 + TWILIGHT 근사 ·
## 피해 30+20d9" -> "액티브 · 피해 30+20d9". A provenance remark in
## parentheses goes too: "재사용 2.0초(TWILIGHT 설정)" -> "재사용 2.0초".
const PART_WORDS: Array[String] = ["추정", "근사", "정책", "우선하", "산식", "원작 수치", "원작 확인"]
## A part that is only a provenance label: "원본 + TWILIGHT 설정", "TWILIGHT 설계".
const PROVENANCE_PART := "^\\s*(원본\\s*(실행\\s*)?\\+\\s*)?TWILIGHT(\\s*(설정|설계|자체 설정|밸런스|확정 규칙))?\\s*$"
const PROVENANCE_PARENS := "\\s*\\([^()]*(TWILIGHT|추정|근사|원작 확인|원본|설정)[^()]*\\)"
## A table identifier or file hash in parentheses: "(MaxDonateCount)",
## "(1a2b3c4d)". Two humps are left alone: 마법 주문서(ComeOn) is an item.
const KEY_PARENS := "\\s*\\((?:[0-9a-f]{8}|(?:[A-Z][a-z]+){3,})\\)"
static var _keys: RegEx = null
static var _parens: RegEx = null
static var _pure: RegEx = null

static func _drop_provenance(text: String) -> String:
	if _parens == null:
		_parens = RegEx.create_from_string(PROVENANCE_PARENS)
		_pure = RegEx.create_from_string(PROVENANCE_PART)
		_keys = RegEx.create_from_string(KEY_PARENS)
	var value: String = _keys.sub(_parens.sub(text, "", true), "", true)
	if not value.contains(" · ") and _pure.search(value) == null: return value
	var kept: Array[String] = []
	for part: String in value.split(" · "):
		var note: bool = _pure.search(part) != null
		for word: String in PART_WORDS:
			if part.contains(word): note = true
		if not note: kept.append(part)
	return " · ".join(kept)

## Text an original text node must send through body() on release screens:
## provenance words, internal keys, or TWILIGHT inside a sentence (the bare
## game name on its own line, as in 설정 정보's 버전, stays).
const FILTER_PATTERN := "추정|근사|원본#|@@@|TWILIGHT[^\\n]"
static var _filter: RegEx = null

static func needs_filter(text: String) -> bool:
	if not (text.contains("TWILIGHT") or text.contains("추정") or text.contains("근사") or text.contains("원본#") or text.contains("@@@")): return false
	if _filter == null: _filter = RegEx.create_from_string(FILTER_PATTERN)
	return _filter.search(text) != null

## One line of a dialog or notice as a release (phone) screen shows it, or ""
## when the whole line is a developer note.
static func line(text: String, developer: bool = FLAGS.developer_ui()) -> String:
	if developer: return text
	var value: String = _drop_provenance(IDENTITY.clean_message(IDENTITY.strip_build_tags(text)))
	# "523 원본 폴더 …" names the data version: a developer note before the
	# inline "원본 " removal below would hide that.
	if value.contains("523") and IDENTITY.developer_wording(value.replace("TWILIGHT", "")): return ""
	var had_word: bool = false
	for word: String in INLINE_WORDS:
		if value.contains(word):
			had_word = true
			value = value.replace(word, "")
	value = value.strip_edges()
	if IDENTITY.developer_wording(value): return ""
	if had_word:
		for word: String in NOTE_WORDS:
			if value.contains(word): return ""
	return value

## A multi-line body: each line through line(); dropped lines disappear.
static func body(text: String, developer: bool = FLAGS.developer_ui()) -> String:
	if developer: return text
	var kept: Array[String] = []
	for part: String in text.split("\n"):
		var shown: String = line(part, false)
		if not shown.is_empty() or part.strip_edges().is_empty(): kept.append(shown)
	return "\n".join(kept).strip_edges()

## A chat line or notice (hud.show_message / append_log) on a release screen.
## The owners write their reasons for logs and tests ("물리 개체 3개를 …",
## "선택한 개체·수량·영수증 요청 필요 · 아이템 보존"); the player reads the
## same sentence without the internal nouns, and a " · " part that only talks
## about proofs, wiring or ledgers goes. Nothing left: the original notice
## UITextData_Korean 16572.
const NOTICE_LINES := {"매입 대상이 아닙니다": "판매할 수 없는 아이템입니다.", "구매 제한 · 유형": "지금은 구매할 수 없는 상품입니다.", "시험·더미": "이용할 수 없는 아이템입니다.", "옛 지도 저장을 523 기란": "옛 지도의 캐릭터를 기란 마을로 옮겼습니다.", "이전 아이템 523 교체 보류": "이전 아이템을 바꾸지 못했습니다. 기존 아이템은 그대로입니다."}
const NOTICE_SWAPS := [["같은 이름의 523 원본으로", "같은 이름의 새 아이템으로"], ["같은 이름의 원본이 없는", "같은 이름이 없는"], ["원문 학습", "학습"], ["원본 물리 ", ""], ["물리 묶음", "묶음"], ["물리 개체", "개체"], ["실제 원본 ", ""], ["실제 소지 개체", "개체"], ["실제 개체", "개체"], ["아이템 개체", "개체"], ["아이템은 개체를", "아이템은 하나를"], ["개체나", "아이템이나"], ["개체를", "아이템을"], ["개체의", "아이템의"], ["개체로", "아이템으로"], ["개체는", "아이템은"], ["개체가", "아이템이"], ["개체와", "아이템과"], ["개체", "아이템"]]
const OWNER_WORDS: Array[String] = ["영수증", "증명", "소유자", "장부", "견적", "정체", "잔량", "미연결", "연결 대기", "연결 필요", "연결 확인", "미해석", "미매핑", "채택", "명세", "바인딩", "응답 오류", "receipt", "owner", "policy"]
const KEPT_PART := "(아이템|주문서|재료|소지|보유|소유|상자|스킬서|스킬북|카드|회복제|보상|상태|요청)( 상태)? ?보존$|[a-z]_[a-z]"
## Original names that hold one of the words above (every ItemClass, SpellClass,
## BuffClass and BuffCard name was put through notice(); player_notice_names_test).
const ORIGINAL_NAMES: Array[String] = ["결정체", "증명의 코인", "영웅의 증명", "용기의 증명", "신성검사의 증명", "용자의 증명", "상인의 증명서", "영수증 (이벤트)"]
static var _kept: RegEx = null
static var _suspect: RegEx = null

## One search decides whether a text has anything for the steps below to change:
## most combat and pickup lines do not.
static func _suspect_pattern() -> String:
	var words: Array[String] = ["523", "원본", "원작", "보존", "[a-z]_[a-z]", KEY_PARENS.trim_prefix("\\s*"), "\\([^()]*설정"]
	var plain: Array = OWNER_WORDS + IDENTITY.DEVELOPER_WORDS + PART_WORDS + NOTE_WORDS + NOTICE_LINES.keys() + NOTICE_SWAPS.map(func(swap: Array) -> String: return swap[0])
	for word: String in plain:
		if not words.has(word): words.append(word)
	# A first-letter test spares most positions the whole list.
	var first: String = "a-z("
	for word: String in words:
		if not word[0] in "[\\(" and not first.contains(word[0]): first += word[0]
	return "(?=[%s])(?:%s)" % [first, "|".join(words)]

static func notice(text: String, developer: bool = FLAGS.developer_ui()) -> String:
	if developer: return text
	if _kept == null:
		_kept = RegEx.create_from_string(KEPT_PART)
		_suspect = RegEx.create_from_string(_suspect_pattern())
	if _suspect.search(text) == null: return text
	# The names step aside while the sentence around them is read.
	for index: int in ORIGINAL_NAMES.size(): text = text.replace(ORIGINAL_NAMES[index], char(0xE000 + index))
	for known: String in NOTICE_LINES:
		if text.contains(known): return NOTICE_LINES[known]
	var lines: Array[String] = []
	for raw: String in text.split("\n"):
		var parts: Array[String] = []
		# "이름 · 원본#239" is an item name, not two parts.
		for part: String in IDENTITY.clean_message(raw).split(" · "):
			var internal: bool = _kept.search(part) != null
			for word: String in OWNER_WORDS: internal = internal or part.contains(word)
			if internal: continue
			for swap: Array in NOTICE_SWAPS: part = part.replace(str(swap[0]), str(swap[1]))
			parts.append(part)
		if not parts.is_empty(): lines.append(" · ".join(parts))
	var shown: String = body("\n".join(lines), false)
	if shown.is_empty(): return IDENTITY.unavailable()
	for index: int in ORIGINAL_NAMES.size(): shown = shown.replace(char(0xE000 + index), ORIGINAL_NAMES[index])
	return shown
