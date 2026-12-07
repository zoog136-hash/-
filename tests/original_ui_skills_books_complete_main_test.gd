extends SceneTree
## Real taps on original 523 skill / book controls that used to stay hidden
## (actual Main, the private 523 pack):
## - 스킬 카드 합성 (source_main_skill_card_window): Nd_Reward shows 실패 횟수 for
##   the compose grade (deck-41 merge failures recorded by the TJ feature, open
##   against all) and 보상 받기 answers: no record / no coupon says what it
##   needs; with a record the count follows it.
## - 몬스터 도감 (source_main_monsterbook_window, progression enabled for the
##   run): 일반 도감 / 미션 도감 / 도감 컬렉션 tabs take real taps; 미션 도감
##   lists only the books that reset, 도감 컬렉션 shows Nd_Effect with the
##   summed effective options (or its empty line) and hides the book list.
## Without the private pack only the scripts load.
const QA = preload("res://tests/qa_class_selection.gd")
const SKILL = preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BOOK = preload("res://scripts/ui/original_ui/source_main_monsterbook_window.gd")
var checks: int = 0
var failures: Array[String] = []
var w: Node
var hud: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILLS_BOOKS_COMPLETE_FAIL ", label)
	return ok

func frames(n: int) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 12; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap_node(node: Node) -> bool:
	if not is_instance_valid(node) or not node.has_meta("source_button"): return false
	var area: Control = node.get_meta("source_button")._input_area
	if not is_instance_valid(area) or not area.is_visible_in_tree(): return false
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(3)
	return true

func kit_node(window: RefCounted, suffix: String) -> Node:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok", false) else null

func kit_text(window: RefCounted, suffix: String) -> String:
	var node: Node = kit_node(window, suffix)
	return str(node.get_meta("source_text").original_options.text) if node != null and node.has_meta("source_text") else ""

func visible_node(node: Node) -> bool:
	return is_instance_valid(node) and node.is_visible_in_tree()

func message() -> String:
	return str(hud.message_label.text)

func run() -> void:
	check(SKILL != null and BOOK != null, "scripts load")
	check(BOOK.tab_books([{"ID": 1, "ResetType": 0}, {"ID": 2, "ResetType": 1}], "mission").size() == 1 and BOOK.tab_books([{"ID": 1, "ResetType": 0}, {"ID": 2, "ResetType": 1}], "basic")[0].ID == 1 and BOOK.tab_books([{"ID": 1}], "collection").is_empty(), "도감 tabs split the books by ResetType")
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", true)
	if not SOURCE.not_installed():
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000.0
		hud = w.hud
		root.size = Vector2i(2048, 919)
		if check(QA.enter_game(w, "기사"), "actual Main entry"):
			await frames(8)
			w.set_process(false)
			w.player.set_physics_process(false)
			await skill_card_reward()
			await monsterbook_tabs()
		w.queue_free()
		await frames(4)
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", false)
	print("ORIGINAL_UI_SKILLS_BOOKS_COMPLETE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func skill_window() -> RefCounted:
	return hud.original_main_ui_controller._feature_windows.get("skill_cards")

func skill_card_reward() -> void:
	hud.open_skill_cards()
	await frames(3)
	var window: RefCounted = skill_window()
	if not check(window != null and window.is_open(), "the original skill card window opens from the HUD"): return
	check(await tap_node(kit_node(window, "Nd_SkillCard_Tab/Btn_Compose_Off")), "합성 tab takes a real tap")
	await frames(2)
	window = skill_window()
	var c: String = SKILL.COMPOSE_INFO
	check(visible_node(kit_node(window, c + "Nd_Reward")), "실패 횟수 / 보상 받기 is drawn on the 합성 tab")
	check(kit_text(window, c + "Nd_Reward/Label_Title") == "실패 횟수", "the gauge is titled 실패 횟수")
	check(kit_text(window, c + "Nd_Reward/Label_Num") == "00" and kit_text(window, c + "Nd_Reward/Label_Num_1") == "00", "no recorded failure counts 00 / 00")
	check(await tap_node(kit_node(window, c + "Nd_Reward/Btn_Reward")) and message().contains("실패 기록이 없습니다"), "보상 받기 without a record says so: " + message())
	# A recorded deck-41 failure of the compose grade (TJ history type 31).
	var state: Dictionary = w.tj_coupons.core.state
	var before: Array = state.get("history", []).duplicate(true)
	state["history"] = before + [{"id": "test-skill-fail", "history_type": 31, "deck": 41, "grade": int(window.compose_grade), "time": 1}]
	window._stage()
	await frames(2)
	check(kit_text(window, c + "Nd_Reward/Label_Num") == "01" and kit_text(window, c + "Nd_Reward/Label_Num_1") == "01", "a recorded failure counts 01 / 01")
	check(await tap_node(kit_node(window, c + "Nd_Reward/Btn_Reward")) and message().contains("TJ의 쿠폰"), "보상 받기 without a coupon says what it needs: " + message())
	if window._set_fixed(true).get("ok", false):
		await frames(2)
		check(not visible_node(kit_node(window, c + "Nd_Reward")), "확정 합성 shows its own line instead of the gauge")
	state["history"] = before
	window.close()

func book_window() -> RefCounted:
	return hud.original_main_ui_controller._feature_windows.get("monsterbook")

func monsterbook_tabs() -> void:
	if not check(w.monsterbook523.loaded(), "the 523 monster book definitions load"): return
	hud.open_monsterbook523()
	await frames(3)
	var window: RefCounted = book_window()
	if not check(window != null and window.is_open(), "the original monster book opens from the HUD"): return
	var P: String = BOOK.P
	check(window.page == "basic" and visible_node(kit_node(window, "Label_BasicGuide")) and not visible_node(kit_node(window, "Label_MissionGuide")), "일반 도감 opens with its guide")
	for book: Dictionary in window._books: check(int(book.get("ResetType", 0)) == 0, "일반 도감 lists a book without a reset: " + str(book.get("Name", "")))
	check(visible_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterMission_Off")) and visible_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterCollection_Off")), "미션 도감 / 도감 컬렉션 tabs are drawn")
	check(await tap_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterMission_Off")), "미션 도감 takes a real tap")
	await frames(2)
	window = book_window()
	check(window.page == "mission" and visible_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterMission_On")) and visible_node(kit_node(window, "Label_MissionGuide")) and not visible_node(kit_node(window, "Label_BasicGuide")), "미션 도감 is selected with its guide")
	check(not window._books.is_empty(), "미션 도감 lists the resetting books: %d" % window._books.size())
	for book: Dictionary in window._books: check(int(book.get("ResetType", 0)) != 0, "미션 도감 lists only resetting books: " + str(book.get("Name", "")))
	check(visible_node(kit_node(window, P + "Nd_Monster_List")) and not visible_node(kit_node(window, P + "Nd_Effect")), "미션 도감 shows the book list")
	check(await tap_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterCollection_Off")), "도감 컬렉션 takes a real tap")
	await frames(2)
	window = book_window()
	check(window.page == "collection" and visible_node(kit_node(window, "Label_CollectionGuide")), "도감 컬렉션 is selected with its guide")
	check(visible_node(kit_node(window, P + "Nd_Effect")) and not visible_node(kit_node(window, P + "Nd_Monster_List")) and not visible_node(kit_node(window, P + "Btn_Sort")), "도감 컬렉션 shows 컬렉션 효과 instead of the book list")
	check(window.collection_rows().is_empty() == window.world().monsterbook523.all_effective_bonuses(str(window.world().monsterbook523_runtime.clock_authority.call())).is_empty(), "the collection rows follow the effective options")
	# An effective MeleeDamage stage of a book at its season clock (the same
	# snapshot monsterbook523_main_ui_test uses) is summed on the page.
	var service: Object = w.monsterbook523
	var flat_stage: Dictionary = {}
	var flat_book: int = 0
	for book: Dictionary in service.books():
		for stage: Dictionary in service.levels(int(book.ID)):
			for bonus: Dictionary in stage.bonuses:
				if service.row("BonusType", int(bonus.BonusTypeID)).get("Name") == "MeleeDamage":
					flat_stage = stage
					flat_book = int(book.ID)
	if check(flat_book != 0, "a book stage gives MeleeDamage"):
		var before: Dictionary = service.export_state()
		var state: Dictionary = before.duplicate(true)
		state.books[str(flat_book)] = {"sequence": 1, "current_epoch": "confirmed-season", "epochs": {"confirmed-season": {"counts": {str(int(flat_stage.ID)): int(flat_stage.Amount)}, "registered": [int(flat_stage.ID)], "claimed": [], "effective_levels": [int(flat_stage.ID)]}}}
		var clock: Callable = w.monsterbook523_runtime.clock_authority
		check(service.import_state(state), "effective option snapshot setup")
		w.monsterbook523_runtime.clock_authority = func() -> String: return "202610290500"
		window._stage()
		await frames(2)
		var rows: Array = window.collection_rows()
		var melee: bool = false
		for row: Dictionary in rows:
			if str(row.value).begins_with("1") or str(row.value).begins_with("+1"): melee = true
		check(not rows.is_empty() and melee, "도감 컬렉션 sums the effective MeleeDamage option: " + str(rows))
		service.import_state(before)
		w.monsterbook523_runtime.clock_authority = clock
	check(await tap_node(kit_node(window, "Nd_Change_Tab/Btn_MonsterBook_Off")), "일반 도감 takes a real tap back")
	await frames(2)
	window = book_window()
	check(window.page == "basic" and visible_node(kit_node(window, P + "Nd_Monster_List")) and not visible_node(kit_node(window, P + "Nd_Effect")), "일반 도감 brings the book list back")
	window.close()
