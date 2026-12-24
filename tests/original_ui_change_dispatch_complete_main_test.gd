extends SceneTree
## Real taps on the original 523 Change_WinTotal pages that used to keep
## original controls hidden (actual Main, the private 523 pack):
## - 변신 / 마법인형 / 성물 list page (source_main_change_window): the 합성 시도
##   보상 gauges show the category's failure points, 도움말 answers,
##   변신 등록 / 인형 등록 puts the selected card in the 빠른 변신 / 빠른 소환
##   save list and takes it out again, 성물 says it has no quick list,
##   Btn_Swap hides / shows the option panel, and the 도펠겡어 card shows its
##   two option rows whose taps explain they are server features.
## - 합성 결과: 카드교체 바로가기 opens 카드 다시 뽑기.
## - 파견 / 탐험 정보: 습득 경험치, 발견 아이템 (a slot opens the item
##   information) and the log rows of a running job.
## - 변신 파견 / 마법인형 탐험 (source_main_card_dispatch_window /
##   source_main_doll_explore_window): 오늘 파견 / 탐험 횟수 shows the runtime
##   count against the original daily limit, the page notices use the page's
##   own words, 일괄 재파견 / 재탐험 with nothing to retry says so, 보관함 사용
##   and the reset button answer, and the batch helper settles and restarts
##   completed / dead jobs through the runtime (a recording runtime).
## - 카드 다시 뽑기 (source_main_card_change_window): 전체 선택 is drawn on the
##   waiting list, a tap turns it off and 전체 확정 then says it needs it.
## Without the private pack the test only checks the scripts load.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CHANGE = preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const DISPATCH = preload("res://scripts/ui/original_ui/source_main_card_dispatch_window.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var w: Node
var hud: Node

class RecordingRuntime extends RefCounted:
	var calls: Array = []
	var refuse_buffs: bool = true
	func claim(id: int, abort: bool = false) -> Dictionary:
		calls.append(["claim", id, abort])
		return {"ok": true}
	func start(spot: int, members: Array, buffs: Array = []) -> Dictionary:
		calls.append(["start", spot, members.duplicate(), buffs.duplicate()])
		if refuse_buffs and not buffs.is_empty(): return {"ok": false, "error": "로컬다이아 부족"}
		return {"ok": true}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CHANGE_DISPATCH_COMPLETE_FAIL ", label)
	return ok

func frames(n: int) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 11; event.position = at; event.pressed = pressed
	root.push_input(event, true)

## A real viewport tap on the source button bound at `node` (a sprite_scene node).
func tap_node(node: Node) -> bool:
	if not is_instance_valid(node) or not node.has_meta("source_button"): return false
	var area: Control = node.get_meta("source_button")._input_area
	if not is_instance_valid(area) or not area.is_visible_in_tree(): return false
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(3)
	return true

## Kit windows: the node at a spec suffix.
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

func confirm() -> bool:
	for attempt: int in 6:
		var dialog: Node = hud.get_node_or_null("Root/TwilightConfirmation")
		if is_instance_valid(dialog) and not dialog.is_queued_for_deletion():
			var button: Control = dialog.confirm_button
			var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
			touch(at, true); await process_frame
			touch(at, false); await frames(2)
			return true
		await process_frame
	return false

func run() -> void:
	check(CHANGE != null and DISPATCH != null, "scripts load")
	await batch_helper()
	if SOURCE.not_installed():
		finish(); return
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
		await change_page()
		await dispatch_pages()
		await dispatch_info()
		await holy_altar()
		await card_change_page()
		await fusion_result_shortcut()
	w.queue_free()
	await frames(4)
	finish()

func finish() -> void:
	print("ORIGINAL_UI_CHANGE_DISPATCH_COMPLETE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, not SOURCE.not_installed(), "change/dispatch windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The batch helper settles each job (dead ones by abort) and restarts it
## with the same cards; a refused buff start retries without the buffs.
func batch_helper() -> void:
	var window = DISPATCH.new()
	var runtime := RecordingRuntime.new()
	var jobs: Array = [
		{"id": 4, "spot_id": 101, "status": "completed", "member_ids": ["a", "b", "c", "d"], "buff_ids": []},
		{"id": 7, "spot_id": 102, "status": "dead", "identity": "e", "buff_ids": [9]},
	]
	var report: Dictionary = window._run_batch(runtime, jobs)
	check(report.get("settled") == 2 and report.get("restarted") == 2, "batch settles and restarts both jobs: " + str(report))
	check(runtime.calls[0] == ["claim", 4, false] and runtime.calls[1] == ["start", 101, ["a", "b", "c", "d"], []], "completed job: full claim then the same four cards: " + str(runtime.calls))
	check(runtime.calls[2] == ["claim", 7, true] and runtime.calls[3] == ["start", 102, ["e"], [9]] and runtime.calls[4] == ["start", 102, ["e"], []], "dead job: abort settlement, then a refused buff start retries without the buff: " + str(runtime.calls))

func change_window() -> RefCounted:
	return hud.original_main_ui_controller._change_window

func change_node(offset: int) -> Node:
	var window: RefCounted = change_window()
	return window._detail.source_nodes.get(offset) if window != null and is_instance_valid(window._detail) else null

func own(category: String, record: Dictionary) -> String:
	var id: String = CHANGE.Cards.card_id(record)
	w.card_draw_fusion.owned[category][id] = true
	w._publish_card_collection_state()
	return id

func open_change(category: String) -> bool:
	if hud.original_main_ui_controller.change_window_is_open(): hud.original_main_ui_controller.close_change_window()
	var opened: bool = hud.call("_open_original_change_window", category)
	await frames(3)
	return opened and change_window() != null and change_window().is_open()

func info_node(offset: int) -> Node:
	return change_window()._info.source_nodes.get(offset)

func change_page() -> void:
	var records: Array = hud.catalog_data.get("변신", [])
	var first: Dictionary = {}
	var doppel: Dictionary = {}
	for record: Variant in records:
		if not record is Dictionary: continue
		if first.is_empty() and CHANGE.GRADE_MEMBERS.has(str(record.get("grade", ""))) and str(record.name) != CHANGE.DOPPELGANGER: first = record
		if str(record.get("name", "")) == CHANGE.DOPPELGANGER and doppel.is_empty(): doppel = record
	if not check(not first.is_empty() and not doppel.is_empty(), "catalog has a 변신 card and 도펠겡어"): return
	var first_id: String = own("변신", first)
	var doppel_id: String = own("변신", doppel)
	# A save from an earlier run must not decide the 등록 / 등록 해제 label.
	w.ui_preferences["quick_card523"] = {}
	w.card_draw_fusion.pity["변신"] = {"희귀": 7, "영웅": 3}
	w._publish_card_collection_state()
	if not check(await open_change("변신"), "변신 list page opens through the HUD route"): return
	var window: RefCounted = change_window()
	# 합성 시도 보상 gauges.
	var shown: int = 0
	for index: int in range(CHANGE.MILEAGE_GAUGES.size()):
		if visible_node(change_node(int(CHANGE.MILEAGE_GAUGES[index][0]))): shown += 1
	check(shown >= 2, "합성 시도 보상 gauges are drawn: %d" % shown)
	var rare: Node = change_node(int(CHANGE.MILEAGE_GAUGES[0][3]))
	check(rare != null and str(rare.get_meta("source_text").original_options.text) == "07", "희귀 gauge counts the saved failure points")
	check(await tap_node(change_node(CHANGE.MILEAGE_HELP)) and (window.probability_scene() != null or message().contains("합성")), "합성 시도 보상 도움말 answers: " + message())
	check(window.probability_scene() != null and window._probability.half == "Nd_TryInfo" and not visible_node(rare), "it opens the reward's cards and shares, as the 합성 tab's ?")
	check(hud.original_main_ui_controller.close_probability_popup() and window.is_open() and visible_node(rare), "the back key closes that popup alone")
	# 변신 등록 on the selected card.
	window._selected = first_id
	window._stage()
	await frames(2)
	var add: Node = change_node(CHANGE.CHANGE_ADD)
	check(visible_node(add), "변신 등록 is drawn")
	check(await tap_node(add), "변신 등록 takes a real tap")
	var quick: Variant = w.ui_preferences.get("quick_card523", {}).get("변신", [])
	check(quick is Array and quick.has(first_id) and message().contains("빠른 변신"), "변신 등록 saves the card in the 빠른 변신 list: " + str(quick) + " " + message())
	var label: Node = change_node(CHANGE.CHANGE_ADD_LABELS[0])
	check(label != null and str(label.get_meta("source_text").original_options.text) == "등록 해제", "a registered card offers 등록 해제")
	check(await tap_node(change_node(CHANGE.CHANGE_ADD)) and not w.ui_preferences.quick_card523["변신"].has(first_id), "a second tap takes it out")
	# 잠금: UITextData 439 / 440, kept out of the 합성 materials.
	w.ui_preferences.erase("card_locks523")
	w.card_draw_fusion.spare["변신"][first_id] = 3
	w._publish_card_collection_state()
	check(await tap_node(info_node(CHANGE.LOCK_OFF[0])) and w.ui_preferences.get("card_locks523", {}).get("변신", []) == [first_id] and message().contains("잠금 상태에서는 합성"), "the open lock locks the card: " + message())
	check(visible_node(info_node(CHANGE.LOCK_ON[0])) and not visible_node(info_node(CHANGE.LOCK_OFF[0])), "a locked card shows the closed lock")
	var fusion: RefCounted = load(CHANGE.CARD_FUSION).new()
	fusion._hud = weakref(hud)
	fusion.category = "변신"
	fusion.grade = str(first.grade)
	fusion._collect()
	check(not fusion._owned_records.any(func(entry: Dictionary) -> bool: return CHANGE.Cards.card_id(entry) == first_id), "a locked card is no 합성 material")
	check(await tap_node(info_node(CHANGE.LOCK_ON[0])) and w.ui_preferences.card_locks523["변신"].is_empty() and message().contains("잠금이 해제되어"), "the closed lock opens it again: " + message())
	fusion._collect()
	check(fusion._owned_records.any(func(entry: Dictionary) -> bool: return CHANGE.Cards.card_id(entry) == first_id), "an unlocked card is listed again")
	# Btn_Swap toggles the option panel.
	check(await tap_node(change_node(CHANGE.SWAP)) and not change_window()._info_shown and not visible_node(change_node(CHANGE.INFO_PROJECT)), "Btn_Swap hides the option panel")
	check(await tap_node(change_node(CHANGE.SWAP)) and change_window()._info_shown and visible_node(change_node(CHANGE.INFO_PROJECT)), "Btn_Swap shows it again")
	# 도펠겡어 options.
	check(not visible_node(change_node(CHANGE.D_OPTION)), "other cards keep Nd_D_Option hidden")
	window._card_pressed(true, doppel_id)
	await frames(2)
	check(visible_node(change_node(CHANGE.D_OPTION)), "selecting 도펠겡어 shows its option rows")
	check(await tap_node(change_node(CHANGE.D_OPTION_BUTTONS[0])) and message().contains("서버 기능"), "도펠겡어 option tap explains it is a server feature: " + message())
	# 성물: no quick list.
	var relics: Array = hud.catalog_data.get("성물", [])
	if check(not relics.is_empty(), "catalog has 성물"):
		var relic_id: String = own("성물", relics[0])
		if check(await open_change("성물"), "성물 page opens"):
			change_window()._selected = relic_id
			change_window()._stage()
			await frames(2)
			check(await tap_node(change_node(CHANGE.CHANGE_ADD)) and message().contains("성물은 빠른 등록"), "성물 변신 등록 says there is no quick list: " + message())
	# 마법인형: 인형 등록.
	var dolls: Array = hud.catalog_data.get("마법인형", [])
	if check(not dolls.is_empty(), "catalog has 마법인형"):
		var doll_id: String = own("마법인형", dolls[0])
		if check(await open_change("마법인형"), "마법인형 page opens"):
			change_window()._selected = doll_id
			change_window()._stage()
			await frames(2)
			check(str(change_window()._detail._bindings[CHANGE.APPLY].get("title", "")) == "즉시 소환", "마법인형 is summoned, not transformed into")
			var doll_label: Node = change_node(CHANGE.CHANGE_ADD_LABELS[0])
			check(doll_label != null and str(doll_label.get_meta("source_text").original_options.text) == "인형 등록", "마법인형 shows 인형 등록: %s %s %s" % [change_window()._category, change_window()._selected, str(doll_label.get_meta("source_text").original_options.text) if doll_label != null else "null"])
			check(await tap_node(change_node(CHANGE.CHANGE_ADD)) and w.ui_preferences.quick_card523.get("마법인형", []).has(doll_id), "인형 등록 saves into 빠른 소환")
	w.ui_preferences["quick_card523"] = {}
	hud.original_main_ui_controller.close_change_window()

## 파견 / 탐험 정보 popup: 습득 경험치, 발견 아이템 and the log of a running job.
func dispatch_info() -> void:
	var item_id: int = 0
	for id: String in w.skill_awakening.core.cards:
		var book: Dictionary = w.skill_awakening.core.book_requirement(id)
		if not book.is_empty():
			item_id = int(book.item_class_id)
			break
	if not check(item_id > 0, "a real item class for the loot"): return
	for key: String in ["card_dispatch", "doll_explore"]:
		var opened: Dictionary = hud.original_main_ui_controller.try_open_feature_window(key)
		await frames(3)
		var window: RefCounted = hud.original_main_ui_controller._feature_windows.get(key)
		if not check(opened.get("handled", false) and window != null and window.is_open(), key + " opens for the info popup"): continue
		var cards: Array = window._owned_cards()
		var spots: Array = window._spots()
		if not check(not cards.is_empty() and not spots.is_empty(), key + " has an owned card and a spot"): continue
		var identity: String = str(cards[0].card.identity)
		var spot: Dictionary = spots[0]
		var runtime: Object = w.expedition_local
		var before: Array = runtime.state.jobs.duplicate(true)
		var job: Dictionary = {"id": 990001, "spot_id": int(spot.ID), "group_id": 0, "deck_id": window.deck, "cost": 0, "identity": identity, "member_ids": [identity],
			"duration": 600, "remaining": 300, "status": "running", "completion_reward_id": 0,
			"sim": {"policy": window.MODEL.policy(), "level": 1, "hp": 80, "max_hp": 100, "elapsed": 300, "next_event": 60, "events": 1, "resurrections": 0,
				"exp": "1000", "loot": {"%d:1:0" % item_id: 3}, "rng_state": "1", "last_wall": runtime.now(), "last_event": "테스트 사냥"}}
		runtime.state.jobs.append(job)
		window._spot_pressed(int(spot.ID))
		await frames(3)
		check(window.popup == "info", key + " opens the info popup: " + str(window.last_result).substr(0, 300))
		var info: Node2D = null
		for node: Node in window._scene.find_children("*", "Node2D", true, false):
			if node.get("source_member") == (window.EXPLORE_INFO if key == "doll_explore" else window.INFO_POPUP): info = node
		if not check(info != null, key + " info popup scene is mounted"):
			runtime.state.jobs = before
			continue
		var slot_button: Node = null
		var log_rows: int = 0
		for node: Node in info.find_children("*", "Node2D", true, false):
			if node.get_meta("original_ui_source", {}).get("scene") == window.SLOT and node.has_meta("source_button"): slot_button = node
			if node.get_meta("original_ui_source", {}).get("scene") == window.EXPLORE_LOG_ROW and node.has_meta("source_text"): log_rows += 1
		check(log_rows > 0, key + " shows the run's log rows: %d" % log_rows)
		var rows: Array = window.exp_rows(runtime.state.jobs[-1])
		check(rows.size() == 1 and int(rows[0].gain) == 1000, key + " splits the run's experience: " + str(rows))
		check(window.loot_rows(job).size() == 1 and int(window.loot_rows(job)[0].amount) == 3, key + " lists the run's loot")
		check(slot_button != null and await tap_node(slot_button) and hud.original_main_ui_controller.item_tooltip_is_open(), key + " 발견 아이템 slot opens the item information")
		if hud.original_main_ui_controller.item_tooltip_is_open(): hud.original_main_ui_controller.close_item_tooltip()
		runtime.state.jobs = before
		window._close_popup()
		window.close()
		await frames(2)

## 성물 제단 (Change_PrayView): the 성물 page's Btn_Pray tab opens it, its
## altars carry the deck-98 spots and a spot opens the 수집 popup.
func holy_altar() -> void:
	if not check(await open_change("성물"), "성물 page opens for 성물 제단"): return
	var tab: Node = null
	for node: Node in change_window()._scene.find_children("Btn_Pray_Off", "", true, false): tab = node
	check(tab != null and tab.is_visible_in_tree(), "성물 제단 tab is drawn on the 성물 page")
	check(await tap_node(tab), "성물 제단 takes a real tap")
	await frames(3)
	var window: RefCounted = hud.original_main_ui_controller._feature_windows.get("holy_altar")
	if not check(window != null and window.is_open(), "성물 제단 opens: " + str(hud.original_main_ui_controller.original_main_ui_status if "original_main_ui_status" in hud.original_main_ui_controller else "")): return
	var filled: Dictionary = window.last_result.get("filled", {})
	check(window.deck == 98 and not window._spots().is_empty(), "성물 제단 lists the 성물 deck's spots: %d" % window._spots().size())
	var count: String = kit_text(window, window._option_path() + "Nd_Retry/Nd_Count/Label")
	check(count.begins_with("오늘 수집 횟수"), "성물 제단 shows today's count: " + count)
	check(kit_text(window, "Change_PrayView/Nd/Text_Notice").contains("제단"), "성물 제단 notice names the altars")
	var marker: Node = null
	var spot_buttons: int = 0
	for node: Node in window._scene.find_children("*", "Node2D", true, false):
		if not node.has_meta("source_button"): continue
		var spot_button: Variant = node.get_meta("source_button")
		if spot_button._activation.get_method() == &"_spot_pressed": spot_buttons += 1
		if not node.is_visible_in_tree(): continue
		if spot_button._activation.get_method() == &"_spot_pressed" and spot_button._input_available() and marker == null: marker = node
	check(marker != null and await tap_node(marker) and window.popup == "set", "an altar spot takes a real tap and opens the 수집 popup: %s · marker %s · spots %s · buttons %d" % [window.popup, str(marker), str(filled.get("spots")), spot_buttons])
	window._close_popup()
	window.close()
	await frames(2)

func dispatch_pages() -> void:
	for key: String in ["card_dispatch", "doll_explore"]:
		var opened: Dictionary = hud.original_main_ui_controller.try_open_feature_window(key)
		await frames(3)
		var window: RefCounted = hud.original_main_ui_controller._feature_windows.get(key)
		if not check(opened.get("handled", false) and window != null and window.is_open(), key + " opens: " + str(opened)): continue
		var verb: String = "파견" if key == "card_dispatch" else "탐험"
		var p: String = window._p()
		var limit: int = window.daily_limit()
		check(limit > 0, key + " reads the original daily limit")
		var count: String = kit_text(window, p + "Nd_Map/Nd_Option/Nd_Retry/Nd_Count/Label")
		check(count == "오늘 %s 횟수: %d/%d" % [verb, w.expedition_local.attempts_used(str(window.deck)), limit] and visible_node(kit_node(window, p + "Nd_Map/Nd_Option/Nd_Retry/Nd_Count/Label")), key + " shows today's count: " + count)
		check(kit_text(window, p + "Text_Notice_3").contains("일괄 재" + verb) and kit_text(window, p + "Text_Notice_2").begins_with("◈ " + verb), key + " notices use the page's words")
		check(kit_text(window, p + "Text_Notice").contains(str(window.concurrent_limit())), key + " notice names the concurrent limit")
		check(await tap_node(kit_node(window, p + "Nd_Map/Nd_Option/Nd_Retry/Btn_Batch")) and message().contains("일괄 재" + verb), key + " 일괄 재" + verb + " answers with nothing to retry: " + message())
		check(await tap_node(kit_node(window, p + "Nd_Map/Nd_Option/Nd_Storage/Nd_Use/Btn_On")) and message().contains("보관함"), key + " 보관함 사용 answers: " + message())
		check(await tap_node(kit_node(window, p + "Nd_Map/Nd_Option/Nd_Reset/Btn_reset")) and message().contains("05시"), key + " reset answers: " + message())
		window.close()
		await frames(2)

func card_change_page() -> void:
	hud.open_card_change()
	await frames(3)
	var window: RefCounted = hud.original_main_ui_controller._feature_windows.get("card_change")
	if not check(window != null and window.is_open(), "카드 다시 뽑기 opens from the HUD"): return
	if window._owned_mode: window._toggle_owned(); await frames(2)
	check(visible_node(kit_node(window, "Nd_CheckBox_All/Btn_On")) and window.select_all, "전체 선택 is drawn checked on the waiting list")
	check(await tap_node(kit_node(window, "Nd_CheckBox_All/Btn_On")) and not window.select_all and visible_node(kit_node(window, "Nd_CheckBox_All/Btn_Off")), "a tap turns 전체 선택 off")
	check(await tap_node(kit_node(window, "Btn_Confirm")) and message().contains("전체 선택"), "전체 확정 without 전체 선택 says so: " + message())
	check(await tap_node(kit_node(window, "Nd_CheckBox_All/Btn_Off")) and window.select_all, "a second tap turns it on again")
	window.close()

## 합성 결과 (Change_Fusion_All): 카드교체 바로가기 closes the result and opens
## 카드 다시 뽑기.
func fusion_result_shortcut() -> void:
	var records: Array = hud.catalog_data.get("변신", [])
	if not check(not records.is_empty(), "catalog has 변신 cards for the fusion result"): return
	var view: Dictionary = (records[0] as Dictionary).duplicate(true)
	hud.present_card_reveal("변신", {"ok": true, "result": view, "success": true}, true)
	await frames(4)
	var result: RefCounted = hud.original_main_ui_controller._feature_windows.get("fusion_result")
	if not check(result != null and result.is_open(), "the 합성 결과 window opens for a 변신 fusion"): return
	check(visible_node(kit_node(result, "Nd_Btn_Change")), "카드교체 바로가기 is drawn")
	check(result.completed_collection().is_empty() == not visible_node(kit_node(result, "Nd_ButtonSet_Collection")), "컬렉션 완성 바로가기 follows an unseen completed collection")
	check(await tap_node(kit_node(result, "Nd_Btn_Change/Button")), "카드교체 바로가기 takes a real tap")
	await frames(3)
	var change: RefCounted = hud.original_main_ui_controller._feature_windows.get("card_change")
	check(not result.is_open() and change != null and change.is_open(), "카드교체 바로가기 opens 카드 다시 뽑기")
	if change != null and change.is_open(): change.close()
	await frames(2)
	await fusion_collection_shortcut()

## 컬렉션 완성 바로가기 (Nd_ButtonSet_Collection): owning every card of a
## 변신 collection completes it; the fusion result names it and its
## 바로가기 opens the 변신 컬렉션 window.
func fusion_collection_shortcut() -> void:
	var lookup: Dictionary = {}
	for record: Variant in hud.catalog_data.get("변신", []):
		if record is Dictionary: lookup[CHANGE.Cards.card_id(record)] = record
	var target: Dictionary = {}
	for row: Dictionary in w.card_collections.snapshot("변신"):
		if bool(row.get("completed", false)): continue
		var plain: bool = not (row.get("requirements", []) as Array).is_empty()
		for requirement: Variant in row.get("requirements", []):
			if not requirement is Dictionary or bool(requirement.get("awakened", false)) or str(requirement.get("category", "변신")) != "변신" or not lookup.has(str(requirement.get("id", ""))): plain = false
		if plain and (target.is_empty() or row.requirements.size() < target.requirements.size()): target = row
	if not check(not target.is_empty(), "a 변신 collection can be completed by owning its cards"): return
	for requirement: Dictionary in target.requirements: own("변신", lookup[str(requirement.id)])
	w.card_collections.invalidate()
	var done: Array[String] = w.card_collections.reconcile()
	if not done.is_empty(): hud.note_card_collection_completion(done)
	check(hud.collection_row_unseen("card", str(target.id)), "the completed collection is unseen: " + str(target.get("name", "")))
	var view: Dictionary = (lookup[str(target.requirements[0].id)] as Dictionary).duplicate(true)
	hud.present_card_reveal("변신", {"ok": true, "result": view, "success": true}, true)
	await frames(4)
	var result: RefCounted = hud.original_main_ui_controller._feature_windows.get("fusion_result")
	if not check(result != null and result.is_open(), "the 합성 결과 window opens for the collection card"): return
	var label: String = kit_text(result, "Nd_ButtonSet_Collection/Label_Text")
	check(visible_node(kit_node(result, "Nd_ButtonSet_Collection/Btn_Collection")) and label.ends_with("컬렉션 완성") and label != " 컬렉션 완성", "컬렉션 완성 바로가기 names the collection: " + label)
	check(await tap_node(kit_node(result, "Nd_ButtonSet_Collection/Btn_Collection")), "컬렉션 완성 바로가기 takes a real tap")
	await frames(3)
	var collection: RefCounted = hud.original_main_ui_controller._feature_windows.get("card_collection")
	check(not result.is_open() and collection != null and collection.is_open() and collection.category == "변신", "컬렉션 완성 바로가기 opens the 변신 컬렉션 window")
	if collection != null and collection.is_open(): collection.close()
