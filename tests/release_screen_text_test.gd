extends SceneTree
## 2026-11-20: developer wording ("검증", "원본#", "523", "source", "미설치",
## "연결 대기", "TWILIGHT 근사") reached release (phone) screens. Messages and
## logs become the original notice, version tags are dropped from ordinary
## sentences, window subtitles/notes disappear, the loading screen speaks of
## "준비", icon status words and the 고급/개발 settings are debug-only.
##   godot --headless --path <repo> --script res://tests/release_screen_text_test.gd
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("RELEASE_SCREEN_TEXT_FAIL: " + label)

func _initialize() -> void:
	var notice: String = IDENTITY.screen_text("검증된 장비 수치 입력 미설치", false)
	check(IDENTITY.screen_text("원본523 제작 · 장검", false) == "제작 · 장검", "a version tag is dropped, the sentence stays")
	check(IDENTITY.screen_text("고블린에게 523 피해", false) == "고블린에게 523 피해", "numbers such as damage 523 stay")
	check(IDENTITY.screen_text("임시 퀘스트는 종료되었습니다 · 최신523 원본 팩을 설치하세요", false) == notice, "pack instructions become the notice")
	check(IDENTITY.screen_text("523 아덴 지도를 열 수 없습니다: x", false) == notice, "523 as the data version becomes the notice")
	check(IDENTITY.screen_text("공성 포인트 · 원본#195371 ×1 습득", false) == "공성 포인트 ×1 습득", "internal IDs are removed")
	check(IDENTITY.screen_text("원본 탄약 발사 연결 대기", false) == notice and IDENTITY.screen_text("source missing", false) == notice, "연결 대기/source become the notice")
	check(IDENTITY.screen_text("원본523 제작 · 장검", true) == "원본523 제작 · 장검", "debug builds keep the full text")
	check(IDENTITY.screen_note("원본 523 혈맹 표 · 로컬 1인 혈맹", false) == "혈맹 표 · 로컬 1인 혈맹", "subtitle loses its version tag")
	check(IDENTITY.screen_note("원본 장비 가공 UI 연결 대기", false) == "" and IDENTITY.screen_note("TWILIGHT 근사", false) == "", "developer subtitles disappear")
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud.contains("description = preload(\"res://scripts/ui/source523_item_identity.gd\").screen_note(description)"), "window subtitles pass the release filter")
	check(not hud.contains("UI.label(\"현황판은 원본 523 UI 팩"), "UI-pack notes pass the release filter")
	var loading: String = FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd")
	check(not loading.contains("\"원본 %s 검증·정리 중…\"") and not loading.contains("\"검증 완료\"") and loading.contains("\"%s 준비 중…\""), "the loading screen says 준비, not 검증")
	var settings: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_settings.gd")
	check(settings.contains("if preload(\"res://scripts/boot/build_flags.gd\").developer_ui(): _lazy_section(stack,\"advanced\""), "고급/개발 settings are debug-only")
	check(not settings.contains("드랍 · 523\"") and not settings.contains("전환 · 523\""), "settings titles carry no version tag")
	var visual: String = FileAccess.get_file_as_string("res://scripts/ui/item_visual.gd")
	check(visual.contains("item_name.strip_edges() != \"\" and preload(\"res://scripts/boot/build_flags.gd\").developer_ui()"), "icon status words are debug-only")
	var panel := VBoxContainer.new()
	var dev_label := Label.new(); dev_label.text = "523 원본 폴더를 선택하고, 원하는 구역의 기본값을 적용할 수 있습니다."; panel.add_child(dev_label)
	var plain := Label.new(); plain.text = "지도 좌표·충돌·몬스터 배치를 변경하지 않는 시각 설정입니다."; panel.add_child(plain)
	var tagged := Button.new(); tagged.text = "원본523 장비 강화 정보"; panel.add_child(tagged)
	check(preload("res://scripts/ui/release_text.gd").scrub(panel, true) == 0, "debug builds keep panel text")
	preload("res://scripts/ui/release_text.gd").scrub(panel, false)
	check(not dev_label.visible and plain.visible and plain.text.begins_with("지도 좌표") and tagged.text == "장비 강화 정보", "release panels hide developer notes and drop version tags")
	panel.free()
	var settings_src: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_settings.gd")
	# 2026-12-10 PR3: the screen-wide filter (release_screen_scrub.gd, over
	# release_text line/body) also re-reads the workspace while it is shown.
	check(settings_src.contains("release_screen_scrub.gd\").scrub(entry.body)") and hud.contains("release_screen_scrub.gd\").scrub(workspace)") and hud.contains("release_screen_scrub.gd\").watch(workspace)"), "settings sections and workspace windows are scrubbed and re-read while shown")
	_ui_audit_2026_11_21(hud)
	_ui_audit_2026_12_24(hud)
	print("RELEASE_SCREEN_TEXT_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

## 2026-11-21 UI audit (every menu, HUD button and feature window touched in
## the real Main): developer words left outside the scrubbed workspace -
## the field coordinates, the 아인하사드 panel, confirmation dialogs, HUD
## messages and the 질서의 연금 notice.
func _ui_audit_2026_11_21(hud: String) -> void:
	var release := preload("res://scripts/ui/release_text.gd")
	check(release.line("TWILIGHT 추가 비용 500 아데나", false) == "추가 비용 500 아데나", "a needed line keeps its sentence without TWILIGHT")
	check(release.line("원본 파견 비용 50다이아 · HP 50%로 부활합니다.", false) == "파견 비용 50다이아 · HP 50%로 부활합니다.", "원본 is dropped inside a cost line")
	check(release.line("원본 수치를 우선하며, 부족한 규칙은 TWILIGHT 추정 설정으로 진행합니다", false) == "", "a policy note line disappears")
	check(release.line("원본523 정의 미등록", false) == "", "a developer-only line disappears")
	check(release.line("탐험 출발", false) == "탐험 출발" and release.line("TWILIGHT 근사", true) == "TWILIGHT 근사", "plain lines stay; debug keeps everything")
	check(release.body("아데나 100 소모 · 8시간\n원본 수치를 우선하며 TWILIGHT 추정 설정", false) == "아데나 100 소모 · 8시간", "a dialog body keeps its cost lines only")
	check(release.line("TWILIGHT 탐험 로컬다이아", false) == "탐험 로컬다이아", "a dialog title loses TWILIGHT")
	var confirmation: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_confirmation.gd")
	check(confirmation.contains("RELEASE_TEXT.line(title)") and confirmation.contains("description = RELEASE_TEXT.body(description)"), "confirmation dialogs pass the release line filter")
	var base_hud: String = FileAccess.get_file_as_string("res://scripts/hud.gd")
	check(base_hud.count("text = preload(\"res://scripts/ui/release_text.gd\").notice(text)\n\ttext = preload(\"res://scripts/ui/source523_item_identity.gd\").screen_text(text)") == 2, "HUD messages and log lines drop developer words line by line before the notice")
	check(release.notice("아데나 100 소모 · 8시간\n원본 수치를 우선하며 TWILIGHT 추정 설정", false) == "아데나 100 소모 · 8시간", "a message keeps its needed line only: " + release.notice("아데나 100 소모 · 8시간\n원본 수치를 우선하며 TWILIGHT 추정 설정", false))
	check(release.notice("원본 파견 비용 50다이아 · HP 50%로 부활합니다.", false) == release.line("원본 파견 비용 50다이아 · HP 50%로 부활합니다.", false), "a message's needed line keeps its sentence")
	check(release.notice("원본 수치를 우선하며 TWILIGHT 추정 설정", true) == "원본 수치를 우선하며 TWILIGHT 추정 설정", "a debug message keeps everything")
	check(not hud.contains("\"원본 좌표  %d, %d\"") and hud.contains("coordinates_readout.text = \"좌표  %d, %d\" % [source_cell.x,source_cell.y]"), "the field coordinates read 좌표, not 원본 좌표")
	var v20: String = FileAccess.get_file_as_string("res://scripts/hud_v20.gd")
	check(v20.contains("\"\\n※ 기본 축복 소모량은 TWILIGHT 조정값\" if preload(\"res://scripts/boot/build_flags.gd\").developer_ui() else \"\""), "the 아인하사드 tuning note is debug-only")
	var refine: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_refine_window.gd")
	# The ContentsControl note is gone from every build, not only from release.
	check(not refine.contains("ContentsControl Refine") and not refine.contains("get(\"refine_contents_enabled\")"), "질서의 연금 never writes the ContentsControl note into the original message slot")
	check(refine.contains("_mode.begins_with(\"amount:\") and preload(\"res://scripts/boot/build_flags.gd\").developer_ui()"), "질서의 연금 developer notes are debug-only")

## 2026-12-24 UI audit: wording that was still developer text after the phone
## filter (formula dumps in the field log, item and recipe numbers, English
## category and clan names, "자체", "사용자 결정", "서버 세트"), and messages whose
## meaning the filter destroyed. The texts come from their owners' functions
## and go through the same notice() / body() a phone screen uses.
const LEAKS: Array[String] = ["원본", "원문", "자체", "TWILIGHT", "미확인", "보류", "미해석", "추정", "근사", "사용자 결정", "서버 세트", "patch523", "m523", "#", "[1", "Quest", "Craft", "Etc", "Dungeon", "피격률", "리덕션 0", "AC ", "MR ", "연결 대기", "설정입니다"]

func _plain(text: String, label: String) -> void:
	var release := preload("res://scripts/ui/release_text.gd")
	for shown: String in [release.notice(text, false), release.body(text, false)]:
		check(not shown.is_empty() and (shown != IDENTITY.unavailable() or text == IDENTITY.unavailable()), label + " keeps its meaning: " + text)
		for word: String in LEAKS: check(not shown.contains(word), label + " shows \"%s\": %s" % [word, shown])

func _ui_audit_2026_12_24(hud: String) -> void:
	var flags := preload("res://scripts/boot/build_flags.gd")
	var kept: bool = flags.release_screens_preview
	flags.release_screens_preview = true
	var world := FileAccess.get_file_as_string("res://scripts/world.gd")
	# Every combat line with a rate hands its arithmetic to _combat_math.
	var logs: int = 0
	for line: String in world.split("\n"):
		if not line.contains("hud.append_log(") or not (line.contains("명중 %") or line.contains("내성 %") or line.contains("치명타 %") or line.contains("적중률 %")): continue
		logs += 1
		check(line.contains("_combat_math("), "combat arithmetic stays in developer builds: " + line.strip_edges().left(120))
	check(logs >= 30 and world.contains("return format % values if preload(\"res://scripts/boot/build_flags.gd\").developer_ui() else \"\""), "the combat log rule covers the hit lines (%d)" % logs)
	check(not world.contains("\"원본523 제작 · \" + recipe_id") and not world.contains("원문 지형에서 확인된 보행 경로") and not world.contains("str(route.land_name)]"), "world messages carry no recipe id, developer sentence or table land name")
	_plain("이동할 수 없습니다.", "a blocked ground tap")
	_plain("제작 성공 · 마족의 지팡이 ×1", "the craft line")
	# The coordinate label opens the tile inspector in developer builds only.
	check(hud.contains("if BUILD_FLAGS_UI.developer_ui():\n\t\tcoordinates_readout.mouse_filter = Control.MOUSE_FILTER_STOP") and hud.contains("if not BUILD_FLAGS_UI.developer_ui() or not event is InputEventScreenTouch"), "a phone tap on the coordinates never draws the tile grid")
	var quests := preload("res://scripts/quests/quest_auto_runner.gd")
	check(quests.completion_line(1, 0, 32000000, 0) == "퀘스트 완료 1개 · EXP +32,000,000", "a claimed quest names what was gained: " + quests.completion_line(1, 0, 32000000, 0))
	_plain(quests.completion_line(2, 1500, 0, 30), "a claimed quest")
	var craft := preload("res://scripts/ui/renewal_crafting.gd")
	var recipe: Dictionary = {"result":{"item":"마족의 지팡이 · 원본#235","level":0,"quantity":1},"craft_conditions":{"server_limit_set_id":1672,"min_level":0,"max_level":0,"user_decision":{"no_repeat":true}},
		"outcomes":[{"label":"성공","probability":990000,"item":"마족의 지팡이","level":0,"quantity":1},{"label":"실패","probability":10000,"item":"지급 없음","empty_result":true}]}
	var question: String = craft.craft_question(recipe, "patch523:262128", 1) + craft.success_text(recipe)
	check(question == "마족의 지팡이를 제작 하시겠습니까?\n제작 성공 확률은 99% 입니다.", "the craft question is the original one: " + question)
	_plain(question, "the craft question")
	check(craft.craft_question(recipe, "patch523:262128", 1200).begins_with("마족의 지팡이 1,200개를 제작"), "several products are counted")
	recipe.outcomes[1] = {"label":"대성공","probability":10000,"item":"마족의 지팡이","level":1,"quantity":1}
	check(craft.success_text(recipe) == "", "a recipe that cannot fail names no failure rate")
	var board := preload("res://scripts/ui/original_ui/source_main_status_board.gd")
	for category: String in ["Quest", "Craft", "Etc", "Dungeon"]: _plain(str(board.CATEGORY_LABELS.get(category, category)), "현황판 category")
	var overview := preload("res://scripts/ui/original_ui/source_main_map_overview.gd")
	check(overview._direction("글루딘 마을") == "로" and overview._direction("에바왕국 입구") == "로" and overview._direction("기란 감옥") == "으로" and overview._direction("오만의 탑 1") == "로", "으로 / 로 follows the name")
	var pass_window := preload("res://scripts/ui/original_ui/source_main_pass_window.gd")
	var season_end: int = int(Time.get_unix_time_from_datetime_string("2027-02-24T05:00:00")) - 9 * 3600
	check(pass_window._dated("◈ 시즌 패스 (일반, 프리미엄) 는 11월 18일 까지 구매 가능합니다.", [season_end - 100, season_end]) == "◈ 시즌 패스 (일반, 프리미엄) 는 2월 24일 까지 구매 가능합니다.", "the pass notice names this season's last day")
	var guardian: RefCounted = preload("res://scripts/growth/guardian_source.gd").new()
	check(guardian.availability({"server_limit_set_id":5}) == IDENTITY.unavailable() and guardian.availability({}) == "", "a server-limited guardian says the original notice")
	var titles := preload("res://scripts/titles/title_personal523.gd")
	check(titles.NAME_ERROR.begins_with("사용할 수 없는 개인 호칭입니다.") and titles.NAME_ERROR.contains("2~16자"), "a refused name states the lengths")
	var combinations: String = FileAccess.get_file_as_string("res://scripts/combinations/view.gd")
	check(combinations.contains("if BuildFlags.developer_ui():\n\t\tvar install: Button") and not combinations.contains("TWILIGHT 설정입니다"), "조합 has no install button or setting note on a phone")
	var combination_view: GDScript = preload("res://scripts/combinations/view.gd")
	check(combination_view.CHOOSE == "조건을 만족한 조합 중 하나를 선택하여 효과를 적용받을 수 있습니다." and combination_view.HELP.begins_with("특정 조합의 변신, 마법인형, 아이템을 보유 중일 때, 조합 조건을 만족할 수 있습니다.") and combination_view.APPLYING == "적용중", "조합 speaks the original page's sentences")
	check(combination_view.KIND_NAMES == {14:"변신 ",4:"마법인형 "}, "a 변신 and a 마법인형 condition of one name differ")
	var clans: Array = preload("res://scripts/ai_users/ai_user_state.gd").rules().get("clans", [])
	check(not clans.is_empty(), "the AI clans are listed")
	var popup := preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
	var host := ClanHost.new()
	for clan: Dictionary in clans: check(popup._clan_name(host, str(clan.id)) == str(clan.name) and str(clan.name) != str(clan.id), "the death popup names the clan %s" % clan.id)
	check(popup._clan_name(host, "테스트혈맹") == "테스트혈맹" and popup._clan_name(host, "") == "", "an unknown clan text stays as it is")
	# What a phone must still say after the filter: missing game data, who hit
	# whom, and what a failed 제작 takes.
	var pack := preload("res://scripts/boot/source523_pack.gd")
	var scrub := preload("res://scripts/ui/release_screen_scrub.gd")
	var broken := PackedStringArray(["원본 리소스 팩: 연결 실패 (sha256)", "%s: 없음 → %s 설치 필요" % [pack.ADDON_NAMES.ui, pack.ADDON_FILES.ui], "%s: 파일 누락/손상 → x.zip 다시 설치" % pack.ADDON_NAMES.equipment_smelt, pack.cooked_feedback_status_line("missing")])
	check("\n".join(pack.problem_lines(broken)) == "게임 자료가 없거나 손상되었습니다.\n메인 화면 자료가 없거나 손상되었습니다.\n장비 제련 자료가 없거나 손상되었습니다.\n전투 효과 자료가 없거나 손상되었습니다.", "every missing or damaged part is named: " + str(pack.problem_lines(broken)))
	check(scrub.body("\n".join(pack.problem_lines(broken))) == "\n".join(pack.problem_lines(broken)), "the phone filter keeps those lines")
	check(pack.problem_lines(PackedStringArray(["원본 리소스 팩: 연결됨", "%s: 설치됨 (1a2b3c4d)" % pack.ADDON_NAMES.ui, "%s: 선택 설치 → x.zip" % pack.ADDON_NAMES.equipment_smelt, pack.cooked_feedback_status_line("installed")])).is_empty(), "an installed pack says nothing")
	check(world.contains("\"%s에게 %d 피해를 입었습니다%s\" % [attacker.monster_name") and world.contains("\"%s의 공격 MISS\" % [attacker.monster_name]") and world.contains("\"%s에게 %s 공격 MISS\" % [target.monster_name"), "the log tells a hit taken from a hit dealt without the arithmetic")
	check(craft.failure_text(false, true) == "실패하면 아데나만 사라지고 재료는 남습니다." and craft.failure_text(true, false) == "실패하면 재료가 사라집니다." and craft.failure_text(true, true).contains("아데나") and craft.failure_text(false, false) == "실패해도 재료는 남습니다.", "a failed 제작 names everything it takes")
	flags.release_screens_preview = kept

class ClanUsers extends RefCounted:
	func clan_display(id: String) -> Dictionary: return preload("res://scripts/ai_users/ai_user_state.gd").clan_record(id)
class ClanHost extends RefCounted:
	var ai_users := ClanUsers.new()
