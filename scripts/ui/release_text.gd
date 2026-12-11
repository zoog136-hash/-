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
## 2026-12-11 (문양 옵션 "· 자체 근사 · 설정 가능"): "설정 가능" says a
## TWILIGHT estimate can be switched in settings; it is not original text.
const PART_WORDS: Array[String] = ["추정", "근사", "정책", "우선하", "산식", "원작 수치", "원작 확인", "설정 가능"]
## A part that is only a provenance label: "원본 + TWILIGHT 설정", "TWILIGHT 설계".
const PROVENANCE_PART := "^\\s*(원본\\s*(실행\\s*)?\\+\\s*)?TWILIGHT(\\s*(설정|설계|자체 설정|밸런스|확정 규칙))?\\s*$"
const PROVENANCE_PARENS := "\\s*\\([^()]*(TWILIGHT|추정|근사|원작 확인|원본|설정)[^()]*\\)"
static var _parens: RegEx = null
static var _pure: RegEx = null

static func _drop_provenance(text: String) -> String:
	if _parens == null:
		_parens = RegEx.create_from_string(PROVENANCE_PARENS)
		_pure = RegEx.create_from_string(PROVENANCE_PART)
	var value: String = _parens.sub(text, "", true)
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
