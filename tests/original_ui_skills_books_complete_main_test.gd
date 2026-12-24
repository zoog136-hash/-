extends SceneTree
## Real taps on original 523 skill / book controls that used to stay hidden
## (actual Main, the private 523 pack):
## - 스킬 카드 합성 (source_main_skill_card_window): Nd_Reward (실패 횟수 /
##   보상 받기, the TJ coupon retry) and 실패 이력 조회 were removed with the TJ
##   coupon system (2026-12-08) and stay hidden on the 합성 tab.
## - 몬스터 도감 (source_main_monsterbook_window, progression enabled for the
##   run): 일반 도감 / 미션 도감 / 도감 컬렉션 tabs take real taps; 미션 도감
##   lists only the books that reset, 도감 컬렉션 shows Nd_Effect with the
##   summed effective options (or its empty line) and hides the book list.
## Without the private pack only the scripts load.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SKILL = preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CC = preload("res://scripts/ui/original_ui/source_main_card_collection_window.gd")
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
			await card_collection_page()
			await awakening_exp()
		w.queue_free()
		await frames(4)
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", false)
	print("ORIGINAL_UI_SKILLS_BOOKS_COMPLETE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, not SOURCE.not_installed(), "skills/books windows on actual Main")))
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
	check(not visible_node(kit_node(window, c + "Nd_Reward")), "the removed 실패 횟수 / 보상 받기 (TJ retry) is not drawn on the 합성 tab")
	check(not visible_node(kit_node(window, "SkillCard_Tab_Compose/Nd_Fail_History")), "the removed 실패 이력 조회 is not drawn on the 합성 tab")
	check(not window.has_method("reward_progress") and not window.has_method("_claim_reward") and not window.has_method("_fail_history") and w.get("tj_coupons") == null, "no TJ reward / history code remains")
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
	await monsterbook_story_rewards(window)
	window.close()

## 보상 slots and the 스토리 page of the selected book.
func monsterbook_story_rewards(window: RefCounted) -> void:
	if not check(window.selected != 0, "a book is selected"): return
	var P: String = BOOK.P
	var stage: Dictionary = window._current_stage(window.selected)
	var views: Array = window.reward_views(stage)
	check(views.size() == stage.get("rewards", []).size() and int(window.last_result.get("filled", {}).get("rewards", -1)) == views.size(), "보상 draws one slot per original reward: %d %s" % [views.size(), str(window.last_result.get("filled", {}))])
	var slot: Node = null
	for scene: Node in find_scenes(kit_node(window, P + "Nd_Monster_Info/Nd_Info/Nd_Reward/ListView_Reward")):
		slot = scene
	if not views.is_empty():
		var btn: Node = first_button(slot)
		var before: String = message()
		check(btn != null and await tap_node(btn), "a reward slot takes a real tap")
		if int(views[-1].class_id) <= 0: check(message().contains(str(views[-1].title)), "a non-item reward names itself: " + message())
		else:
			var controller: Node = hud.original_main_ui_controller
			check(controller.item_tooltip_is_open(), "an item reward opens the item information")
			controller.close_item_tooltip()
			await frames(2)
	# 스토리: a second tap on the selected row.
	var row_pressed: Node = null
	for scene: Node in find_scenes(kit_node(window, P + "Nd_Monster_List/ListView_Folders")):
		# MonsterBook_CollectionList Panel/Btn_Pressed (CSB offset 5300).
		var pressed: Node = scene.source_nodes.get(5300) if "source_nodes" in scene else null
		if pressed != null and pressed.is_visible_in_tree(): row_pressed = pressed
	check(row_pressed != null and await tap_node(row_pressed), "the selected book row takes a second real tap")
	await frames(2)
	window = book_window()
	var book: Dictionary = w.monsterbook523.row("MonsterBook", window.selected)
	check(window.story_open and visible_node(kit_node(window, P + "Nd_Story")) and not visible_node(kit_node(window, P + "Nd_Monster_Info/Nd_Info")), "the second tap opens 스토리: %s %s %s" % [window.story_open, visible_node(kit_node(window, P + "Nd_Story")), str(window.last_result).substr(0, 300)])
	var title: String = kit_text(window, P + "Nd_Story/Text_StoryTitle")
	check(not title.is_empty() and title == str(w.monsterbook523.row("DescData_Korean", int(book.get("StoryTitleDescID", 0))).get("Description", book.get("Name", ""))), "스토리 shows the original title: " + title)
	var unlocked: bool = window.story_unlocked(window.selected)
	check(visible_node(kit_node(window, P + "Nd_Story/Nd_Lock")) == not unlocked and kit_text(window, P + "Nd_Story/Nd_Lock/Text_Lock").contains("%d단계" % int(book.get("StoryOpenLevel", 0))), "스토리 is locked until its stage: " + kit_text(window, P + "Nd_Story/Nd_Lock/Text_Lock"))
	check(await tap_node(kit_node(window, P + "Nd_Story/Btn_Close")), "스토리 Btn_Close takes a real tap")
	await frames(2)
	window = book_window()
	check(not window.story_open and visible_node(kit_node(window, P + "Nd_Monster_Info/Nd_Info")), "Btn_Close returns to the book information")

## 카드 컬렉션: 즐겨찾기 marks a collection (listed first, saved) and the
## 현황 circles draw their rate on the original rings.
func card_collection_page() -> void:
	w.ui_preferences.erase("card_collection_bookmarks523")
	hud.open_normal_card_collections("변신")
	await frames(3)
	var window: RefCounted = hud.original_main_ui_controller._feature_windows.get("card_collection")
	if not check(window != null and window.is_open(), "카드 컬렉션 opens from the HUD"): return
	var rows: Array = window._filtered_rows
	if not check(rows.size() >= 2, "카드 컬렉션 lists collections: %d" % rows.size()): return
	var target: String = str(rows[1].get("id", ""))
	var star: Node = null
	var scene1: Node = built_row(window, 1)
	if scene1 != null: star = scene1.find_child("BookMark_Off", true, false)
	check(star != null and star.is_visible_in_tree(), "즐겨찾기 is drawn on a collection row")
	check(await tap_node(star) and window.bookmarks().has(target) and message().contains("즐겨찾기"), "즐겨찾기 takes a real tap: " + str(window.bookmarks()) + " " + message())
	await frames(2)
	window = hud.original_main_ui_controller._feature_windows.get("card_collection")
	check(str(window._filtered_rows[0].get("id", "")) == target and w.ui_preferences.get("card_collection_bookmarks523", {}).get("변신", []).has(target), "a marked collection is listed first and saved")
	if "--collection-progress" in OS.get_cmdline_user_args():
		await _filters(window,target)
	var scene0: Node = built_row(window, 0)
	var on: Node = scene0.find_child("BookMark_On", true, false) if scene0 != null else null
	check(on != null and on.is_visible_in_tree() and await tap_node(on) and not window.bookmarks().has(target), "a second tap on 즐겨찾기 unmarks it")
	await frames(2)
	window = hud.original_main_ui_controller._feature_windows.get("card_collection")
	check(await tap_node(kit_node(window, CC.P + "Nd_Info_Set/Nd_Info_Effect/Btn_Collection_Condition")), "컬렉션 현황 takes a real tap")
	await frames(2)
	window = hud.original_main_ui_controller._feature_windows.get("card_collection")
	var base: String = CC.P + "Nd_Info_Set/Nd_Info_Condition/Panel_Condition/"
	for graph: String in ["Nd_Item_Register/Graph_Register", "Nd_Item_Complete/Graph_Complete"]:
		var node: Node = kit_node(window, base + graph)
		var sprite: Variant = node.get_meta("source_sprite") if node != null and node.has_meta("source_sprite") else null
		var expected: float = float(window._graphs.get(base + graph, -1.0))
		check(visible_node(node) and sprite is Sprite2D and is_equal_approx(float((sprite as Sprite2D).get_meta("source_radial_fill", -1.0)), clampf(expected, 0.0, 1.0)), graph + " draws its rate radially: %s" % expected)
	window.close()
	w.ui_preferences.erase("card_collection_bookmarks523")

## 스킬 각성 경험치: an awakened card, a spare same-grade duplicate, the tab,
## material stepping and one paid feed through the confirmation.
func _growth_touch(page: RefCounted,key: String) -> bool:
	for suffix: String in [page.XL+"ListView_Material",page.XC+"ListView_Swipe/ListView_1",page.XC+"ListView_Swipe/ListView_2",page.XC+"ListView_Swipe/ListView_3"]:
		var list: Dictionary=page._list(page._scene,page._out,suffix)
		if not list.get("ok",false):continue
		for row: Node in list.content.get_children():
			if not row.has_meta("skill_growth_card") or row.get_meta("skill_growth_card")!=key:continue
			for part: Node in row.source_nodes.values():
				if not part.has_meta("source_checkbox"):continue
				var area: Control=part.get_meta("source_checkbox")._input_area
				if not area.is_visible_in_tree():continue
				await tap_node_control(area)
				return true
	return false

func awakening_exp() -> void:
	var runtime: RefCounted = w.skill_awakening
	var identity: String = ""
	var spare_id: String = ""
	for id: String in runtime.core.cards:
		var card: Dictionary = runtime.core.cards[id]
		if card.category != "변신" or not runtime.core.eligibility(id).ok or runtime.core.book_requirement(id).is_empty(): continue
		for other: String in runtime.core.cards:
			var o: Dictionary = runtime.core.cards[other]
			if other != id and o.category == "변신" and int(o.source_card.GradeID) == int(card.source_card.GradeID) and runtime.core.eligibility(other).ok and not bool(o.source_card.get("IsNoMergeOut", false)):
				spare_id = other
				break
		if not spare_id.is_empty():
			identity = id
			break
	if not check(not identity.is_empty(), "an eligible skill target with a same-grade material"): return
	w.card_draw_fusion.owned["변신"][identity] = true
	w.card_draw_fusion.owned["변신"][spare_id] = true
	w.card_draw_fusion.spare["변신"][spare_id] = 2
	w.gold = 100000000
	var required: Dictionary = runtime.core.book_requirement(identity)
	check(preload("res://scripts/loot/patch523_item_inventory.gd").commit(w, [{"item_class_id": required.item_class_id, "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind": "skill_exp_test"}), "a skill awakening book supplied")
	hud.open_card_skill_awakening("변신", identity)
	await frames(3)
	var page: RefCounted = hud.original_main_ui_controller.feature_window("card_awakening")
	if not check(page != null and page.is_open(), "스킬 각성 opens"): return
	# The page's own 각성 commit (the runtime accepts it only from the open page).
	var awakened: Dictionary = page._awaken(1, identity, runtime.progress.revision, page._scene.get_instance_id())
	await frames(3)
	if not check(awakened.get("ok", false), "the card is awakened: " + str(awakened.get("error", ""))): return
	if hud.source_awakening_result_is_open(): hud.original_main_ui_controller.feature_window("awakening_result").close()
	page._stage()
	await frames(2)
	check(visible_node(kit_node(page, page._tab_bar() + "/Btn_Exp_Off")), "스킬 각성 경험치 tab is drawn")
	check(await tap_node(kit_node(page, page._tab_bar() + "/Btn_Exp_Off")) and page.tab == "exp", "스킬 각성 경험치 takes a real tap")
	await frames(2)
	var XL: String = page.XL
	var XC: String = page.XC
	check(visible_node(kit_node(page, XL + "Btn_Production")) and not visible_node(kit_node(page, "Change_Awaken_Skill")), "the 경험치 page replaces the 각성 page")
	check(kit_text(page, XL + "Panel_Exp_Before/Label_Level") == "Lv.01", "Lv before: " + kit_text(page, XL + "Panel_Exp_Before/Label_Level"))
	check(page.materials().any(func(row: Dictionary) -> bool: return str(row.id) == spare_id), "the spare duplicate is a material: " + str(page.materials()))
	var other: String = "일반" if page._target_grade() != "일반" else "고급"
	page._pick_grade(other)
	await frames(2)
	check(page.materials().is_empty() and kit_text(page, XC + "Nd_Notice/Text_Info") == "카드가 없습니다.", "another grade's row lists no material: " + kit_text(page, XC + "Nd_Notice/Text_Info"))
	page._pick_grade(page._target_grade())
	await frames(2)
	check(not page.materials().is_empty(), "the card's own grade lists its materials")
	page._pick_grade("전체")
	await frames(2)
	check(await tap_node(kit_node(page, XC + "Btn_Use_All")) and not page.material.is_empty(), "자동 등록 picks a material")
	await frames(2)
	check(kit_text(page, XC + "Nd_Notice/Text_Info").contains("사용 가능"), "the picked card is named: " + kit_text(page, XC + "Nd_Notice/Text_Info"))
	check(await tap_node(kit_node(page, XC + "Btn_Next")) and kit_text(page, XC + "Label_PageInfo").begins_with("("), "◀ ▶ steps the materials: " + kit_text(page, XC + "Label_PageInfo"))
	if "--material-touch" in OS.get_cmdline_user_args():
		await tap_node(kit_node(page,XC+"Btn_Cancel_All"))
		var start_gold: int=w.gold
		var start_cards: Dictionary=w.card_draw_fusion.export_state()
		check(await _growth_touch(page,spare_id) and page.material==spare_id,"tap real duplicate card "+str(page.last_result.get("filled",{}).get("previews",{}))+" "+spare_id)
		check(await _growth_touch(page,"picked:"+spare_id) and page.material.is_empty(),"tap selected card to remove")
		check(w.gold==start_gold and start_cards==w.card_draw_fusion.export_state(),"selection and removal never spend")
		check(await _growth_touch(page,spare_id) and page.material==spare_id,"reselect by picture")
		check(await tap_node(kit_node(page,XL+"Btn_Production")),"review selected card")
		var review: Node=hud.get_node_or_null("Root/TwilightConfirmation")
		if check(is_instance_valid(review),"review before spending"):
			await tap_node_control(review.cancel_button)
			await frames(3)
			check(page.material==spare_id and w.gold==start_gold and start_cards==w.card_draw_fusion.export_state(),"cancel preserves selection, currency and cards")
	else:
		page.material = spare_id
		page._stage()
	await frames(2)
	var gold: int = w.gold
	var spare: int = int(w.card_draw_fusion.spare["변신"][spare_id])
	check(await tap_node(kit_node(page, XL + "Btn_Production")), "the feed button takes a real tap")
	var box: Node = hud.get_node_or_null("Root/TwilightConfirmation")
	if check(box != null, "the feed asks for confirmation: material %s · can %s · %s · %s" % [page.material, str(page.growth().get("can_feed")), str(page.growth().get("blocked_reason", "")), message()]):
		while "_pages" in box and box._page + 1 < box._pages.size(): await tap_node_control(box.confirm_button)
		await tap_node_control(box.confirm_button)
		await frames(3)
	var entry: Dictionary = runtime.progress.cards.get(identity, {})
	check(int(str(entry.get("experience", "0"))) > 0 and int(w.card_draw_fusion.spare["변신"].get(spare_id, 0)) == spare - 1 and w.gold < gold, "one material is fed: exp %s · spare %d · %s" % [str(entry.get("experience", "")), int(w.card_draw_fusion.spare["변신"].get(spare_id, 0)), message()])
	check(await tap_node(kit_node(page, page._tab_bar() + "/Btn_Skill_Off")) and page.tab == "skill", "스킬 각성 tab takes a real tap back")
	if page._tab_bar() == "Nd_Awaken_Tab_1":
		check(await tap_node(kit_node(page, "Nd_Awaken_Tab_1/Btn_Option_Off")) and hud.source_option_awakening_is_open(), "옵션 각성 is one tab away")
		var option: RefCounted = hud.original_main_ui_controller.feature_window("option_awakening")
		check(await tap_node(kit_node(option, "Nd_Awaken_Tab_1/Btn_Exp_Off")) and page.is_open() and page.tab == "exp", "and so is 스킬 각성 경험치 합성 from there")
	page.close()

func tap_node_control(area: Control) -> void:
	if not is_instance_valid(area): return
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(3)

## The mounted collection row `index` of the card collection list.
func built_row(window: RefCounted, index: int) -> Node:
	for list: Dictionary in window._scrolls.values():
		if list.has("collection_rows") and list.built.has(index): return list.built[index].scene
	return null

func find_scenes(list: Node) -> Array:
	var found: Array = []
	if list == null: return found
	var content: Variant = list.get_meta("source_list_content", null) if list.has_meta("source_list_content") else null
	if content is Node:
		for child: Node in (content as Node).get_children(): found.append(child)
	return found

func first_button(root: Node) -> Node:
	if root == null: return null
	for node: Node in root.find_children("*", "", true, false):
		if node.has_meta("source_button"): return node
	return null

# The player has the required card, but no awakening and no other met slot.
# Seed that one isolated card through the real ownership model.
func _filters(window: RefCounted, target: String) -> void:
	var wanted: String=""
	var member: Dictionary={}
	for row: Dictionary in window._rows:
		if int(row.met_count)!=0:continue
		for slot: Dictionary in row.requirements:
			if slot.get("awakened",false) and not w.card_draw_fusion.owned.get(slot.category,{}).has(slot.id):
				member=slot
				wanted=str(row.id)
				break
		if not wanted.is_empty():break
	if not check(not wanted.is_empty(),"original collection with unmet awakening"):return
	w.card_draw_fusion.owned[member.category][member.id]=true
	w.card_collections.invalidate()
	w._update_hud()
	var before: Dictionary=w.card_draw_fusion.export_state().duplicate(true)
	for label: String in ["진행 중","완성","미완성","즐겨찾기","전체"]:
		if not check(await tap_node(kit_node(window,CC.P+"Btn_Sort")),"cycle "+label):return
		check(kit_text(window,CC.P+"Btn_Sort/Text_Sort")==label,"visible state "+label)
		var list: Array=window._filtered_rows
		if label=="진행 중":
			check(list.any(func(r: Dictionary)->bool:return str(r.id)==wanted and not r.completed and r.met_count==0),"owned but still needs awakening")
		elif label=="완성":
			check(list.all(func(r: Dictionary)->bool:return r.completed),"only complete")
		elif label=="미완성":
			check(list.any(func(r: Dictionary)->bool:return str(r.id)==wanted) and list.all(func(r: Dictionary)->bool:return not r.completed),"still incomplete")
		elif label=="즐겨찾기":
			check(list.size()==1 and str(list[0].id)==target,"only marked collection")
		else:
			check(list.size()==window._rows.size(),"full collection restored")
	check(w.card_draw_fusion.export_state()==before,"no award or awakening from viewing a row")
	w.card_draw_fusion.owned[member.category].erase(member.id)
	w.card_collections.invalidate()
	w._update_hud()
	window.close()
	hud.open_normal_card_collections("변신")
	await frames(4)
	check(window.is_open() and window.bookmarks().has(target) and window.state==0,"reopen keeps bookmark and all rows")
