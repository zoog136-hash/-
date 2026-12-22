extends SceneTree
## Chat lines and notices drop internal words on release screens
## (release_text.gd notice()). No original name or sentence may be lost to it:
## "정체" is also inside 결정체, "증명" inside 용기의 증명 상자, and such a pickup
## read "지금은 이용할 수 없습니다.". Every original item, skill, buff and card name
## goes through as a pickup line and every UITextData_Korean text as it is.
const TEXT = preload("res://scripts/ui/release_text.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SAMPLES: Array[String] = ["수정 결정체 지팡이", "용기의 증명 상자(이벤트)", "기란성 상인의 증명서", "신성검사의 증명", "마트 영수증 (이벤트)", "마법 주문서(ComeOn)(이벤트)", "글루딘의 저주 (MinMax)", "체력 회복제"]
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PLAYER_NOTICE_NAMES_FAIL: ", label)

## Line ends and the blanks around them are not wording.
func plain(text: String) -> String:
	var lines: Array = []
	for line: String in text.replace("\r", "").split("\n"): lines.append(line.strip_edges())
	return "\n".join(lines).strip_edges()

func run() -> void:
	await process_frame
	for name: String in SAMPLES:
		for form: String in ["%s 1개를 획득했습니다", "%s을(를) 사용했습니다 · 경험치 +120"]:
			check(IDENTITY.screen_text(TEXT.notice(form % name, false), false) == form % name, form % name + " => " + TEXT.notice(form % name, false))
	check(TEXT.notice("수정 결정체 지팡이 · 영수증 증명 불일치 · 아이템 보존", false) == "수정 결정체 지팡이", "the internal parts beside a name still go: " + TEXT.notice("수정 결정체 지팡이 · 영수증 증명 불일치 · 아이템 보존", false))
	var started: int = Time.get_ticks_usec()
	for turn: int in 2000: TEXT.notice("어둠의 정령에게 123의 피해를 입혔습니다", false)
	var cost: float = (Time.get_ticks_usec() - started) / 2000.0
	var names: Dictionary = {}
	var texts: int = 0
	if PRESENCE.definitions():
		for table: String in ["ItemClass", "SpellClass", "BuffClass", "BuffCard", "Class", "NpcClass", "Land"]:
			for column: String in ["DescID", "IdentifiedDescID"]:
				var ids: Variant = ROWS.column(table, column)
				if ids == null: continue
				for id: Variant in ids:
					if typeof(id) in [TYPE_INT, TYPE_FLOAT] and int(id) > 0: names[plain(str(ROWS.row("DescData_Korean", int(id)).get("Description", "")))] = true
		names.erase("")
		var lost: Array[String] = []
		for name: String in names:
			var line: String = name + " 1개를 획득했습니다"
			if plain(IDENTITY.screen_text(TEXT.notice(line, false), false)) != line: lost.append(name)
		check(names.size() > 15000 and lost.is_empty(), "%d original names stay in a pickup line; lost %d: %s" % [names.size(), lost.size(), lost.slice(0, 20)])
		var changed: Array[String] = []
		for row: Dictionary in ROWS.rows("UITextData_Korean"):
			var text: String = plain(str(row.get("Description", "")))
			if text.is_empty(): continue
			texts += 1
			if plain(TEXT.notice(text, false)) != text and IDENTITY.screen_text(text, false) == text: changed.append(text.left(120) + " => " + TEXT.notice(text, false).left(120))
		check(texts > 2000 and changed.is_empty(), "%d original sentences stay; changed %d: %s" % [texts, changed.size(), changed.slice(0, 20)])
	print("PLAYER_NOTICE_NAMES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "names":names.size(), "texts":texts, "microseconds_per_line":snappedf(cost, 0.01)}, not names.is_empty(), "every original name and sentence")))
	quit(0 if failures.is_empty() else 1)
