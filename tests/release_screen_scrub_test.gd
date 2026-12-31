extends SceneTree
## User 2026-12-10 "개발화면 다 정리해" (PR3): the release screen filter
## (scripts/ui/release_screen_scrub.gd) covers what release_text.scrub() left:
## developer-only buttons, option/menu/list items, tab and window titles,
## placeholders, file paths and hashes, and text a panel sets after it opened.
## Debug builds keep every text. Fails if any of that comes back.
const SCRUB := preload("res://scripts/ui/release_screen_scrub.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("RELEASE_SCREEN_SCRUB_FAIL ", note)

func panel() -> Control:
	var box := VBoxContainer.new()
	root.add_child(box)
	return box

func button(parent: Node, text: String) -> Button:
	var b := Button.new(); b.text = text; parent.add_child(b); return b

func run() -> void:
	# Lines.
	check(SCRUB.line("기란 마을") == "기란 마을", "plain text stays")
	check(SCRUB.line("res://data/foo.json 읽음") == "" and SCRUB.line("팩 sha256 1a2b3c") == "" and SCRUB.line("UI/CharacterSelectScene.csb") == "", "paths, files and hashes are developer text")
	# 2026-12-24: notes of the skill summaries (a sealed bake input) read here.
	var skill: String = "액티브 · 원본 523 수치 + TWILIGHT 근사 · 피해 30+20d9 → 자기 강화 [\"meleeDamage\", \"def\"] (8초) · 원본 PC 전용 대상 → 몬스터에 적용(사용자 결정 2026-11-16)"
	check(SCRUB.line(skill) == "액티브 · 피해 30+20d9 → 자기 강화 근거리 대미지, 방어력 (8초) · 몬스터에게 적용", "a skill summary names its stats and no decision date: " + SCRUB.line(skill))
	check(SCRUB.line("대상 약화 [lb]\"taken\"] (3~5초)") == "대상 약화 받는 대미지 (3~5초)", "the escaped list of a rich text too: " + SCRUB.line("대상 약화 [lb]\"taken\"] (3~5초)"))
	check(SCRUB.body("무기: [\"양손검\", \"창\"]\n이전 명칭: []\n대상: 자신") == "무기: 양손검, 창\n대상: 자신", "a skill text lists its weapons without array marks: " + SCRUB.body("무기: [\"양손검\", \"창\"]\n이전 명칭: []\n대상: 자신"))
	check(SCRUB.body("대상: 자신\n자기 대상 비용: SpellCost 34번 조건 적용\nCastDelay 2.0초마다 · LightRadius 13 · 표시 반경 160px · 거리는 칸(CastRange / IsAttackRange)") == "대상: 자신\n2.0초마다 · 표시 반경 160px", "table names leave a skill text, the numbers stay")
	check(SCRUB.line("원본523 ZIP 설치") == "" and SCRUB.line("생성 연출 팩 설치") == "", "installers are developer text")
	check(SCRUB.line("TWILIGHT 추가 비용 500 아데나") == "추가 비용 500 아데나", "a cost keeps its sentence")
	check(SCRUB.body("체력 회복제\nres://x.png\n무게 1") == "체력 회복제\n무게 1", "a body keeps the player's lines")
	# 2026-12-10 PR5: TWILIGHT's own-rule notes (요정 턴 언데드, 총사 래피드 샷, 원정).
	check(SCRUB.line("수치 미확인: 로컬 마법 명중 기반 판정과 보스 제외는 자체 밸런스입니다.") == "", "an own-rule note line goes")
	check(SCRUB.line("2연사/위력38 · 거리/시전/재사용/총알 소모는 자체 설정 · 노드 복원 아님") == "2연사/위력38", "own-rule parts go, the values stay: " + SCRUB.line("2연사/위력38 · 거리/시전/재사용/총알 소모는 자체 설정 · 노드 복원 아님"))
	check(SCRUB.line("탐험 다이아 0 · 자체 교환비1개=아데나10000") == "탐험 다이아 0 · 교환비1개=아데나10000", "the exchange rate stays without 자체")
	check(SCRUB.line("화살 3개 발사") == "화살 3개 발사", "ordinary text with 개 발사 stays")
	# 2026-12-10 coverage pass (보호, 자동 정비).
	check(SCRUB.line("원본523 ZIP을 설치해 주세요") == "자료를 사용할 수 없습니다.", "an install notice reads as a plain notice: " + SCRUB.line("원본523 ZIP을 설치해 주세요"))
	check(SCRUB.line("자체값 저장 · 확인된 원본가는 유지") == "입력값 저장 · 확인된 원본가는 유지", "자체값 is the player's input value: " + SCRUB.line("자체값 저장 · 확인된 원본가는 유지"))
	check(SCRUB.line("원본523 ZIP 설치") == "", "an installer button stays hidden")
	# A release panel.
	var box: Control = panel()
	var keep: Button = button(box, "구매")
	var tagged: Button = button(box, "원본 상세")
	var installer: Button = button(box, "원본523 ZIP 설치")
	var label := Label.new(); label.text = "장검\nTWILIGHT 추정 · 피해 10"; box.add_child(label)
	var note := Label.new(); note.text = "sha256 0f0f"; box.add_child(note)
	var option := OptionButton.new(); option.add_item("기존 TWILIGHT 외형"); option.add_item("res://debug 보기"); option.add_item("클래식"); option.select(0); box.add_child(option)
	var list := ItemList.new(); list.add_item("검 · 원본#233"); list.add_item("방패"); box.add_child(list)
	var tabs := TabBar.new(); tabs.add_tab("TWILIGHT 설정"); tabs.add_tab("TWILIGHT 장비"); box.add_child(tabs)
	var field := LineEdit.new(); field.placeholder_text = "TWILIGHT 이름 검색"; box.add_child(field)
	var menu := MenuButton.new(); menu.text = "메뉴"; menu.get_popup().add_item("개발 검증 지급"); menu.get_popup().add_item("저장"); box.add_child(menu)
	var tip := Button.new(); tip.text = "확인"; tip.tooltip_text = "확인\nuser://save.json"; box.add_child(tip)
	check(SCRUB.scrub(box, true) == 0 and installer.visible and label.text.contains("TWILIGHT"), "debug builds keep every text")
	var changed: int = SCRUB.scrub(box, false)
	check(changed > 0, "release builds filter (%d)" % changed)
	check(keep.visible and keep.text == "구매", "a player button stays")
	check(tagged.visible and tagged.text == "상세", "a tagged button keeps its action")
	check(not installer.visible, "a developer-only button is hidden")
	check(label.text == "장검\n피해 10", "a label keeps the player's lines and parts: " + label.text)
	check(not note.visible, "a developer-only label is hidden")
	check(option.get_item_text(0) == "외형" or not option.get_item_text(0).contains("TWILIGHT"), "option items lose TWILIGHT: " + option.get_item_text(0))
	check(option.is_item_disabled(1) and not option.get_item_text(1).contains("res://"), "a developer option cannot be picked")
	check(not option.text.contains("TWILIGHT"), "the shown option follows its item")
	check(list.get_item_text(0) == "검" and list.get_item_text(1) == "방패", "list items are filtered: " + list.get_item_text(0))
	check(tabs.is_tab_hidden(0) and tabs.get_tab_title(1) == "장비", "a developer tab is hidden, a tagged tab keeps its name: " + tabs.get_tab_title(1))
	check(field.placeholder_text == "이름 검색", "placeholders are filtered: " + field.placeholder_text)
	check(menu.get_popup().is_item_disabled(0) and menu.get_popup().get_item_text(1) == "저장", "developer menu items cannot be picked")
	check(tip.tooltip_text == "확인", "tooltips are filtered: " + tip.tooltip_text)
	check(SCRUB.scrub(box, false) == 0, "a second pass over unchanged text changes nothing")
	# Text set after the panel opened: the watch filters it again when the
	# panel adds nodes or is shown again (no polling), refresh() after an
	# in-place update.
	var watcher: Node = SCRUB.watch(box, false)
	check(watcher != null and SCRUB.watch(box, false) == watcher, "one watch per panel")
	check(SCRUB.watch(box, true) == null, "debug builds start no watch")
	check(not watcher is Timer and watcher.get_children().is_empty(), "the watch does not poll")
	var added := Label.new(); added.text = "새 줄\nres://debug.json"
	box.add_child(added)
	await process_frame; await process_frame
	check(added.text == "새 줄", "a row added later is filtered: " + added.text)
	label.text = "방어구\n원본 팩 sha8 12345678"
	installer.visible = true
	list.set_item_text(1, "TWILIGHT 근사 · 방패")
	box.visible = false; box.visible = true
	await process_frame; await process_frame
	check(label.text == "방어구", "a refreshed label is filtered when shown again: " + label.text)
	check(not installer.visible, "a developer button shown again is hidden again")
	check(not list.get_item_text(1).contains("TWILIGHT"), "a refreshed list is filtered again: " + list.get_item_text(1))
	label.text = "투구\nsha256 abc"
	SCRUB.refresh(box, false); SCRUB.refresh(box, false)
	await process_frame; await process_frame
	check(label.text == "투구", "refresh() filters an in-place update: " + label.text)
	var window := Window.new(); window.title = "TWILIGHT 진단"; box.add_child(window)
	SCRUB.scrub(box, false)
	check(not window.title.contains("TWILIGHT"), "window titles are filtered: " + window.title)
	box.queue_free()
	await process_frame
	print("RELEASE_SCREEN_SCRUB_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
