extends SceneTree
## User report 2026-11-29: the skill detail screen showed developer wording
## ("TWILIGHT 추정", "TWILIGHT 근사") to the player. On the phone's release and
## playtest builds (FLAGS.developer_ui() false) no screen a player opens may show
## "TWILIGHT", "추정", "근사", "원본#" or "@@@": this runs the actual Main with
## the release screens previewed (build_flags.release_screens_preview) and reads
## every visible text (Label, RichTextLabel, Button, tooltip, original UI text
## nodes) of: every skill's detail for every class (스킬 창 상세 보기 and the
## selection sheet), the bag item details (one touch on each slot), and the
## other player windows (상점, 퀘스트, 각성, 합성, 제작, 컬렉션, 설정 정보 …).
## Debug builds (CI, editor, twilight_dev_ui) keep the full verification text.
## 2026-12-10 ("개발화면 다 정리해", PR5): also banned are TWILIGHT's own-rule
## notes (자체), data-version tags (원본523), paths, files, hashes and
## verification words (검수, 디버그, 진단, 개발 검증, ZIP).
## Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FLAGS := preload("res://scripts/boot/build_flags.gd")
const BANNED: Array[String] = ["TWILIGHT", "추정", "근사", "원본#", "@@@", "자체", "원본523", "원본 523", "523 원본", "res://", "user://", ".csb", "sha256", "SHA", "검수", "디버그", "진단", "개발 검증", "개발용", "개발 전용", "ZIP",
	# 2026-12-24 audit: what the filter let through (their owners now say it plainly).
	"사용자 결정", "서버 세트", "m523:", "patch523", "미해석", "미연결", "자료 설치", "Group604", "Gem ID", "축복ID", "자동 대상", "[\""]
## A skill screen names no BonusType, InvokeOptionType or table column either
## (MeleeEvasion 8.0, Defence_CounterBarrier, 하위 주문 114292).
var table_names: RegEx = RegEx.create_from_string("하위 주문|효과\\d{3,}|[A-Za-z]{3,}_[A-Za-z]|[A-Z][a-z]+[A-Z][a-z]+")
var checks: int = 0
var failures: Array[String] = []
var leaks: Dictionary = {}
var screens: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var hud: Node
var pack_mode: bool = false
var blank_details: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("RELEASE_SCREENS_DEV_TEXT_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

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
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(2)

## Every text a player can read on screen now: [node path, text].
func visible_texts(node: Node, out: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree(): return
	if node is Viewport and node != root: return
	var shown: String = ""
	if node is RichTextLabel: shown = (node as RichTextLabel).get_parsed_text()
	elif node is Label: shown = (node as Label).text
	elif node is Button: shown = (node as Button).text
	elif node is LineEdit: shown = (node as LineEdit).text + " " + (node as LineEdit).placeholder_text
	var script: Variant = node.get_script()
	if script != null and str(script.resource_path).ends_with("original_ui/source_text.gd"):
		shown = "\n".join(node.get("source_lines"))
	if not shown.strip_edges().is_empty(): out.append([str(node.get_path()).right(70), shown])
	if node is Control and not (node as Control).tooltip_text.is_empty(): out.append([str(node.get_path()).right(70) + ":tooltip", (node as Control).tooltip_text])
	for child: Node in node.get_children(): visible_texts(child, out)

## Records every banned word on screen under `screen`.
func audit(screen: String) -> int:
	var texts: Array = []
	visible_texts(root, texts)
	var found: int = 0
	for entry: Array in texts:
		var named: RegExMatch = table_names.search(str(entry[1])) if screen.begins_with("skill") else null
		if named != null:
			var key: String = "table name | " + str(entry[1]).substr(maxi(0, named.get_start() - 30), 70).replace("\n", " / ")
			if not leaks.has(key): leaks[key] = {"screen":screen, "node":entry[0], "count":0}
			leaks[key].count += 1
			found += 1
		for word: String in BANNED:
			if str(entry[1]).contains(word):
				var at: int = str(entry[1]).find(word)
				var snippet: String = str(entry[1]).substr(maxi(0, at - 30), 70).replace("\n", " / ")
				var key: String = word + " | " + snippet
				if not leaks.has(key): leaks[key] = {"screen":screen, "node":entry[0], "count":0}
				leaks[key].count += 1
				found += 1
	screens[screen] = found
	return found

func kinds() -> Dictionary:
	var out: Dictionary = {}
	for key: String in screens: out[key.get_slice(":", 0)] = int(out.get(key.get_slice(":", 0), 0)) + 1
	return out

func close_all() -> void:
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	if hud.workspace != null and hud.workspace.visible: hud._close_workspace()
	var ctl: Variant = hud.get("original_main_ui_controller")
	if is_instance_valid(ctl) and ctl.has_method("close_all_windows"): ctl.call("close_all_windows")
	await frames(3)

## Every skill of the class the way the phone shows it: the original 스킬
## window first, then 상세 보기 (the skill window workspace) and a tap on every
## skill of its list, each with its 습득 · 출처 tab and its 원본 상세 window.
func skills(job: String) -> void:
	check(QA.enter_game(world, job), "enter " + job)
	await frames(4)
	world.level = 90
	await close_all()
	hud.open_skills()
	await frames(3)
	audit("skill_window:" + job)
	await close_all()
	hud.open_skills_workspace("")
	await frames(3)
	var view = hud.skills_view
	if not check(is_instance_valid(view), job + " skill window opens"): return
	var cards: ItemList = view.cards
	var seen: int = 0
	for index: int in cards.item_count:
		cards.select(index)
		cards.item_selected.emit(index)
		await frames(1)
		# The phone's compact layout: 상세보기 shows the selected skill.
		var detail_tab: Variant = find_button(hud.workspace, "상세보기")
		if detail_tab != null: (detail_tab as Button).pressed.emit(); await frames(1)
		view._process(1.0)
		var name: String = str(view.selected.get("name", index))
		audit("skill:" + job + ":" + name)
		# The detail stays readable: its name and some description are shown.
		var shown: Array = []; visible_texts(hud.workspace, shown)
		var body: String = "\n".join(shown.map(func(e: Array) -> String: return str(e[1])))
		if not body.contains(name) or body.length() < name.length() + 40: blank_details.append(job + ":" + name)
		var sheet: Variant = view.get("selection_sheet") if "selection_sheet" in view else null
		var tab: Variant = find_button(hud.workspace, "습득 · 출처")
		if tab != null:
			(tab as Button).pressed.emit(); await frames(1)
			audit("skill_source_tab:" + job + ":" + name)
			(tab as Button).pressed.emit(); await frames(1)
		# Release builds label it "상세" (원본 is a developer word there).
		var native: Variant = find_button(hud.workspace, "원본 상세")
		if native == null: native = find_button(hud.workspace, "상세")
		if native != null:
			(native as Button).pressed.emit(); await frames(2)
			audit("skill_original_detail:" + job + ":" + name)
			var ctl: Variant = hud.get("original_main_ui_controller")
			var window: Variant = ctl.call("skill_window") if is_instance_valid(ctl) else null
			if window != null and window.detail_is_open(): window.close_detail()
			await frames(1)
		seen += 1
		var list_tab: Variant = find_button(hud.workspace, "스킬 목록")
		if list_tab != null: (list_tab as Button).pressed.emit(); await frames(1)
	check(seen > 0, job + " skills were opened")

func find_button(node: Node, text: String) -> Variant:
	if node is Button and (node as Button).text == text and (node as Button).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Variant = find_button(child, text)
		if found != null: return found
	return null

func open_bag() -> bool:
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	await close_all()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open() or (hud.workspace != null and hud.workspace.visible)

## One touch on each bag slot shows its detail.
func bag() -> void:
	var names: Array = ["체력 회복제", "마력의 돌", "정령옥", "무기 마법 주문서", "갑옷 마법 주문서", "변신 주문서", "순간이동 주문서", "에테르 결정체"]
	# A spread of equipment, consumables and materials from the catalog.
	var kinds: Dictionary = {}
	for rec: Variant in world.item_db:
		if not rec is Dictionary or str(rec.get("name","")).is_empty(): continue
		var kind: String = str(rec.get("slot","")) + ":" + str(rec.get("type",""))
		if int(kinds.get(kind, 0)) >= 1 or names.size() >= 40: continue
		kinds[kind] = 1
		names.append(str(rec.name))
	# Test setup, not a screen under test: the grant is a developer tool since
	# the user's 2026-12-10 "검수 도구 다 빼", so it runs with the release
	# preview off and the bag is then read with it on again.
	var preview: bool = FLAGS.release_screens_preview
	FLAGS.release_screens_preview = false
	for name: String in names:
		var record: Dictionary = world._find_catalog_item_record(name)
		if record.is_empty(): continue
		world._grant_playtest_catalog_item(name, 1)
	FLAGS.release_screens_preview = preview
	# The developer grant's own log lines ("테스트 도감 지급 …") are setup output.
	hud.log_label.clear()
	if "log_history" in hud: hud.log_history.clear()
	await frames(2)
	if not await open_bag(): return
	hud.refresh_inventory(world.inventory); await frames(2)
	audit("bag")
	var ctl: Variant = hud.get("original_main_ui_controller")
	var view: Variant = ctl.get("_inventory_view") if is_instance_valid(ctl) else null
	if view == null: return
	var touched: int = 0
	for ref: Variant in view.get("_hits").keys():
		if touched >= 40: break
		var control: Control = view._hits[ref].control
		if not is_instance_valid(control) or not control.is_visible_in_tree(): continue
		var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
		if str(hud.original_inventory_hit_at(point).get("reference", "")) != str(ref): continue
		hud.message_label.text = ""
		await tap(point)
		await frames(2)
		audit("bag_item:" + str(ref).get_slice("@@@", 0))
		touched += 1
		# The detail popup closes on the next touch elsewhere.
		await tap(point + Vector2(0, -2000))
	screens["bag_items_touched"] = touched
	check(touched >= 10, "the bag details of a spread of items were read (%d)" % touched)

func _find_script(node: Node, file: String) -> Node:
	var script: Variant = node.get_script()
	if script != null and str(script.resource_path).ends_with(file): return node
	for child: Node in node.get_children():
		var found: Node = _find_script(child, file)
		if found != null: return found
	return null

## Town NPC windows (상점, 매입, 창고, 텔레포트) through their original talk.
func npcs() -> void:
	var seen: Dictionary = {}
	if world.get("field_map") == null: return
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		var actions: Array = npc.get("source523_actions", [])
		if actions.is_empty() or seen.has(str(actions)) or seen.size() >= 8: continue
		seen[str(actions)] = true
		await close_all()
		world.player.global_position = Vector2(float(npc.position[0]), float(npc.position[1])) + Vector2(20, 0)
		await process_frame
		hud.open_npc_dialogue(str(npc.id))
		await frames(4)
		audit("npc_talk:" + str(npc.name))
		var talk: Node = _find_script(hud, "renewal_dialogue.gd")
		if talk != null and is_instance_valid(talk):
			var choices: Array = talk.source_dialogue_model.get("choices", [])
			if not choices.is_empty():
				talk.call("_choice_picked", str(choices[0].next), str(choices[0].action))
				await frames(4)
				audit("npc_window:" + str(npc.name))

## The other player windows.
func windows() -> void:
	var openers: Array = [["상점", "open_shop"], ["퀘스트", "open_quests"], ["창고", "open_warehouse"], ["제작", "open_crafting"],
		["캐릭터", "open_character"], ["상세 능력치", "open_detailed_status"], ["버프 정보", "open_buff_info"], ["재화 정보", "open_currency_info"],
		["현황판", "open_status_board"], ["무기 숙련", "open_weapon_mastery"], ["장비 컬렉션", "open_equipment_collections"],
		["스킬 카드", "open_skill_cards"], ["카드 파견", "open_card_dispatch"], ["성장", "open_growth96"], ["일정", "open_schedule"],
		["설정 정보", "open_settings_info"], ["메뉴", "toggle_menu"], ["지도", "toggle_map"], ["콘텐츠", "open_content523"],
		["아이템 도감", "open_item_book"], ["도미네이션", "open_domination_stone"], ["원정", "open_expedition"]]
	check(not hud.has_method("open_tj_coupons"), "the removed TJ 쿠폰 window has no opener")
	for entry: Array in openers:
		if not hud.has_method(str(entry[1])): continue
		await close_all()
		hud.call(str(entry[1]))
		await frames(4)
		audit("window:" + str(entry[0]))
	# 2026-12-10 (총괄): every other HUD screen that opens without a game
	# object to act on, the 자동 정비 settings in both modes, the equipment
	# category picker and the TWILIGHT 세부 설정 with every foldout open.
	# Screens that act when opened (하딘 이동, 클래스 선택) or need an item,
	# card or slot argument are not opened here.
	var extra: Array = [["자동 정비 · 보관", "open_inventory_automation_settings", ["deposit"]], ["자동 정비 · 매입", "open_inventory_automation_settings", ["sell"]],
		["장비 범주", "open_equipment_category_settings", []], ["세부 설정", "open_settings_info", [true, false]],
		["쿠폰", "open_promo_code", []], ["동결 교환", "open_frozen_exchange", []], ["상점 NPC", "open_npc_shop", []], ["텔레포트", "open_npc_teleport", []],
		["비법서 제작", "open_gacha_craft523", []], ["장비 정보", "open_patch523_equipment_info", []], ["매입", "open_item_sell", []],
		["자동사냥", "open_macro_info", []], ["전투 기록", "open_combat_log", []], ["능력치 분배", "open_stat_distribution", []], ["AI 유저", "open_ai_users", []],
		["혈맹 관리", "open_clan_manage523", []], ["혈맹", "open_clan523", []], ["에스카로스", "open_escaros523", []], ["혈맹 문장", "open_clan_emblem523", []],
		["월드 지도", "open_world_map_from_minimap", []], ["장비 컬렉션(이전)", "open_legacy_equipment_collections", []], ["무기 숙련(원본)", "open_mastery_native", []],
		["인형 탐험", "open_doll_explore", []], ["카드 제작", "open_native_card_craft", []], ["기억의 장소", "open_memory_places", []], ["카드 변경", "open_card_change", []],
		["던전", "open_source_dungeons", []], ["조합", "open_combinations", []], ["반엘릭서", "open_half_elixir", []], ["작위", "open_titles523", []],
		["개인 작위", "open_personal_title523", []], ["토템", "open_totems", []], ["몬스터 도감", "open_monsterbook523", []], ["보호", "open_protection523", []],
		["제련", "open_refine523", []], ["대장간", "open_forge", []], ["축복 제련", "open_bless_refine523", []]]
	for entry: Array in extra:
		if not hud.has_method(str(entry[1])): continue
		await close_all()
		hud.callv(str(entry[1]), entry[2])
		await frames(4)
		audit("window:" + str(entry[0]))
	await fixture_windows()
	for category: String in ["변신", "마법인형", "성물"]:
		await close_all()
		if hud.has_method("open_card_fusion"): hud.open_card_fusion(category)
		await frames(4)
		audit("합성:" + category)
		await close_all()
		if hud.has_method("open_catalog"): hud.open_catalog(category)
		await frames(4)
		audit("도감:" + category)
	for section: String in ["guardians", "emblems"]:
		await close_all()
		if hud.has_method("open_growth"): hud.open_growth(section)
		await frames(4)
		audit("성장:" + section)
	await close_all()

## A record's original item class id ("m523:item:N" or an id field), or 0.
func item_class_id(record: Dictionary) -> int:
	for key: String in ["source_item_class_id", "item_class_id", "ItemClassID", "source523_item_id"]:
		if int(record.get(key, 0)) > 0: return int(record.get(key, 0))
	var source: String = str(record.get("source_id", record.get("id", "")))
	if source.begins_with("m523:item:"): return int(source.trim_prefix("m523:item:"))
	return 0

## 2026-12-10 (총괄): the screens that need a game object, opened the way
## the game opens them, with one representative item, card or slot from the
## bag the bag step filled. A screen that cannot be opened for this profile
## is recorded under screens["not_opened"], not failed.
func fixture_windows() -> void:
	var not_opened: Array[String] = []
	var bag_reference: String = ""
	var bag_uid: String = ""
	var bag_class: int = 0
	var ctl: Variant = hud.get("original_main_ui_controller")
	var view: Variant = ctl.get("_inventory_view") if is_instance_valid(ctl) else null
	if view != null:
		for ref: Variant in view.get("_hits").keys():
			bag_reference = str(ref)
			bag_uid = bag_reference.get_slice("@@@", 1) if bag_reference.contains("@@@") else ""
			bag_class = item_class_id(world._find_catalog_item_record(bag_reference.get_slice("@@@", 0)))
			if bag_class > 0: break
	var potion: Dictionary = world._find_catalog_item_record("체력 회복제")
	var steps: Array = [
		["원본 강화", func() -> Variant: return hud.open_original_enhancement("", [])],
		["강화 주문서 사용", func() -> Variant: return world._activate_inventory_impl("무기 마법 주문서", false)],
		["퀵슬롯 아이템 검색", func() -> Variant: return hud.open_quickslot_item_search(7)],
		["장비523", func() -> Variant: return world._equipment523_open()],
		["일반 카드 컬렉션", func() -> Variant: return hud.open_normal_card_collections("변신")],
		["카드 스킬 각성", func() -> Variant: return hud.open_card_skill_awakening("변신", "")],
		["카드 스킬 성장", func() -> Variant: return hud.open_card_skill_growth("변신", "")],
		["빠른 변신", func() -> Variant: return hud.open_quick_cards("quick_change", "빠른 변신", "ChangeQuick_All")],
		["빠른 소환", func() -> Variant: return hud.open_quick_cards("quick_summon", "빠른 소환", "SummonQuick_All")],
		["획득처", func() -> Variant: return hud.open_item_acquisition523(item_class_id(potion), "체력 회복제") if item_class_id(potion) > 0 else {"ok":false}],
		["가방 강화", func() -> Variant: return hud.open_bag_item_enhancement(bag_reference) if not bag_reference.is_empty() else {"ok":false}],
		["가방 컬렉션", func() -> Variant: return hud.open_bag_item_collection(bag_class, bag_uid) if bag_class > 0 else {"ok":false}],
	]
	for step: Array in steps:
		await close_all()
		hud.message_label.text = ""
		var result: Variant = (step[1] as Callable).call()
		await frames(4)
		var opened: bool = (hud.workspace != null and hud.workspace.visible) or (is_instance_valid(ctl) and ctl.has_method("any_window_open") and ctl.any_window_open())
		if result is Dictionary and not bool((result as Dictionary).get("ok", (result as Dictionary).get("handled", true))) and not opened: not_opened.append(str(step[0]))
		audit("fixture:" + str(step[0]))
	screens["not_opened"] = not_opened
	await close_all()

## The release filter keeps the player's part of a line.
func rules() -> void:
	var R := preload("res://scripts/ui/release_text.gd")
	var T := preload("res://scripts/ui/original_ui/source_text.gd")
	check(R.line("액티브 · 원본 523 수치 + TWILIGHT 근사 · 피해 30+20d9", false) == "액티브 · 피해 30+20d9", "a provenance part goes, the damage stays: " + R.line("액티브 · 원본 523 수치 + TWILIGHT 근사 · 피해 30+20d9", false))
	check(R.line("TWILIGHT 추정 · 마법사 · 미확인 · 액티브 · 미습득", false) == "마법사 · 미확인 · 액티브 · 미습득", "the skill category loses TWILIGHT 추정")
	check(R.line("원본 + TWILIGHT 설정 · 공용 · 일반 · 액티브 · 미습득", false) == "공용 · 일반 · 액티브 · 미습득", "the skill category loses 원본 + TWILIGHT 설정")
	check(R.line("HP 회복 · 지속 3.0초(원본) · 재사용 2.0초(TWILIGHT 설정)", false) == "HP 회복 · 지속 3.0초 · 재사용 2.0초", "provenance remarks in parentheses go")
	check(R.line("체력 회복제 (각인) · 원본#233", false) == "체력 회복제 (각인)", "internal IDs go, the engraved mark stays")
	check(R.line("스킬북 3000 아데나", false) == "스킬북 3000 아데나" and R.line("TWILIGHT 추가 비용 500 아데나", false) == "추가 비용 500 아데나", "plain costs stay")
	check(R.line("TWILIGHT 추정 · 마법사", true) == "TWILIGHT 추정 · 마법사", "debug builds keep the verification text")
	check(not R.needs_filter("0.9.1\nUI 팩 ui46") and not R.needs_filter("TWILIGHT\nUI 팩 ui46") and R.needs_filter("TWILIGHT 매물 3건") and R.needs_filter("동일 등급 추정가"), "original text nodes filter only provenance text (the version lines stay)")
	# 설정 → 버전 정보 (2026-12-10): no bare game name, SHA or OK status line in release.
	var OPTION := preload("res://scripts/ui/original_ui/source_main_option_window.gd")
	var info: Dictionary = {"installed":true,"name":"ui51","sha8":"9056ebe9","outdated":false}
	var shown: String = OPTION.version_text("", info, {"ok":true}, false)
	check(shown == "UI 팩 ui51", "release 버전 정보 shows the pack name only: " + shown)
	check(OPTION.version_text("1.2.3", info, {"ok":false}, false) == "버전 1.2.3\nUI 팩 ui51\n아이템 아이콘 리소스 없음(팩 재설치 필요)", "release 버전 정보 keeps the version and a missing-icons notice")
	check(OPTION.version_text("", info, {"ok":true}, true).begins_with("TWILIGHT\nUI 팩 ui51 (9056ebe9)"), "developer 버전 정보 keeps the full lines")
	FLAGS.release_screens_preview = true
	check(T.shown_text("TWILIGHT 매물 3건 · 동일 등급 추정가") == "매물 3건" and T.shown_text("기란 마을") == "기란 마을", "an original text node draws the player's part only")
	FLAGS.release_screens_preview = false
	check(T.shown_text("TWILIGHT 매물 3건 · 동일 등급 추정가") == "TWILIGHT 매물 3건 · 동일 등급 추정가", "debug builds draw the full text")

## 2026-12-24: phone behaviour of the real Main that is not a window text.
func phone_messages() -> void:
	await close_all()
	# A tap on the coordinates drew the developers' tile grid over the field.
	hud.message_label.text = ""
	var press := InputEventScreenTouch.new()
	press.pressed = true
	hud._on_coordinates_input(press)
	await frames(1)
	check(hud.message_label.text == "" and hud.coordinates_readout.mouse_filter != Control.MOUSE_FILTER_STOP, "the coordinate label does nothing on a phone build: " + hud.message_label.text)
	check(world._combat_math(" · 명중 %d / AC %d / %.1f%%", [63, -156, 9.9]) == "", "the field log carries no hit arithmetic")
	# 퀵슬롯 아이템 등록: names only, and two items of one name can be told apart.
	hud.open_quickslot_item_search(7)
	await frames(4)
	var search: Node = _find_script(hud, "quickslot_item_search.gd")
	if check(search != null, "the quick slot search opens"):
		search._run_search("강화 초록 물약")
		var labels: Array = search._hits.map(func(hit: Array) -> String: return str(hit[2]))
		var seen: Dictionary = {}
		for label: String in labels:
			check(not label.contains("#") and not label.contains("m523:"), "the search shows no item number: " + label)
			check(not seen.has(label), "the search tells items of one name apart: " + label)
			seen[label] = true
		check(not pack_mode or labels.size() >= 2, "the search finds the potions (%d)" % labels.size())
	await close_all()
	# The 현황판 setting view lists the original Korean categories.
	if hud.has_method("open_status_board"):
		hud.open_status_board()
		await frames(4)
		var ctl: Variant = hud.get("original_main_ui_controller")
		var board: Variant = ctl.get("_status_board") if is_instance_valid(ctl) else null
		if board != null and board.is_open():
			board._open_setting("daily")
			await frames(4)
			var shown: Array = []
			visible_texts(root, shown)
			var texts: Array = shown.map(func(entry: Array) -> String: return str(entry[1]).strip_edges())
			for word: String in ["Quest", "Craft", "Etc", "Dungeon"]: check(not texts.has(word), "현황판 shows no English category " + word)
			check(texts.has("퀘스트") and texts.has("던전"), "현황판 shows its categories in Korean")
	await close_all()

func run() -> void:
	snapshot_user("user://")
	rules()
	var developer: bool = OS.get_cmdline_user_args().has("--developer")
	FLAGS.release_screens_preview = not developer
	check(developer or not FLAGS.developer_ui(), "the release screens preview turns developer text off")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	hud = world.hud
	world.set_process(false)
	world.player.set_physics_process(false)
	pack_mode = world.current523_aden_source_active()
	var jobs: Array = world.JOB_CLASS_ORDER
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--jobs="): jobs = Array(arg.trim_prefix("--jobs=").split(","))
	for job: String in jobs: await skills(job)
	var only_skills: bool = OS.get_cmdline_user_args().has("--skills-only")
	await close_all()
	if not only_skills:
		await phone_messages()
		await bag()
		await close_all()
		await npcs()
		await close_all()
		await windows()
	var by_word: Dictionary = {}
	for key: String in leaks: by_word[key.get_slice(" | ", 0)] = int(by_word.get(key.get_slice(" | ", 0), 0)) + int(leaks[key].count)
	check(leaks.is_empty(), "release screens show no developer wording " + str(by_word))
	check(blank_details.is_empty(), "every skill detail still shows its name and text " + str(blank_details.slice(0, 20)) + " of %d" % blank_details.size())
	FLAGS.release_screens_preview = false
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("RELEASE_SCREENS_DEV_TEXT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures.map(func(f: String) -> String: return f.left(400)),"pack_mode":pack_mode,"leaks":leaks,"screens":screens.size(),"kinds":kinds(),"not_opened":screens.get("not_opened",[])}, pack_mode, "release screens over the original 523 map, NPCs and windows")))
	quit(0 if failures.is_empty() else 1)
