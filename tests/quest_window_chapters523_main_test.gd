extends SceneTree
## Audit 2026-12-10 (docs/audit/ORIGINAL_GAP_AUDIT_20261210.md) A3/A7/A8: the
## original quest window cut each tab at 60 rows (completed rows dropped once
## 60 were open), listed bHideUntilGetReward achievements before they were
## done and listed other-server quests. The original Quest_Tab_Main has a
## Nd_Button list of Quest_List_Button rows: the 메인/서브 tabs list one
## QuestLevel chapter at a time (QuestLevel DescID text, Sp_Lock below
## MinLevel). Display only: acceptance and completion stay quest_service's.
## Without the pinned 523 archive: the generated index against its own rules.
## With it, on actual Main through real touches:
##  - quest_view_flags523 equals QuestView/QuestLevel for every quest,
##  - the 메인 tab shows one button per chapter with its original label and
##    lock, opens on the chapter where the story continues, and lists every
##    quest of that chapter (more than the old 60) and nothing else,
##  - a touch on another chapter's button lists that chapter's quests; a
##    touch on a locked chapter changes nothing,
##  - bHideUntilGetReward and other-server quests are not listed,
##  - the reward information popup takes the touches on it after the window
##    rebuilt its scene (a covered 보상 받기 claimed its quest), and a touch
##    on another tab closes it.
## Audit 2026-12-24: tab icons and new marks, experience and card rewards,
## the quest's own story, the 업적 page, the selected row's mark, and a press
## that changes only its rows, texts and slots (the window's scene stays).
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const QUEST_WINDOW = preload("res://tests/qa_quest_window.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_quest_window.gd")
const FLAGS = preload("res://scripts/quests/quest_view_flags523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUEST_WINDOW_CHAPTERS523_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 3) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	check(FLAGS.COUNT == 3621 and FLAGS.ROWS.size() == FLAGS.COUNT * FLAGS.WIDTH and FLAGS.CHAPTERS.size() == 24, "index holds 3,621 quests and 6 QuestLevel bands")
	var ascending: bool = true
	for at: int in range(FLAGS.WIDTH, FLAGS.ROWS.size(), FLAGS.WIDTH):
		if FLAGS.ROWS[at] <= FLAGS.ROWS[at - FLAGS.WIDTH]: ascending = false
	check(ascending and FLAGS.of(236) == PackedInt32Array([1, 1, 0, 0]) and FLAGS.of(1).is_empty(), "index is sorted by ID; quest 236 is 메인 chapter 1; unknown IDs are empty")
	check(WINDOW._quest_chapter(236) == 1 and WINDOW._quest_chapter(1) == 0, "the window reads the chapter from the index")

func index_matches_archive() -> void:
	var mismatches: Array = []
	for at: int in range(0, FLAGS.ROWS.size(), FLAGS.WIDTH):
		var row: Dictionary = ROWS.row("QuestView", FLAGS.ROWS[at])
		var flags: int = (1 if row.get("CannotReveal") == true else 0) | (2 if row.get("bHideUntilGetReward") == true else 0)
		if row.is_empty() or int(row.TypeID) != FLAGS.ROWS[at + 1] or int(row.QuestLevelID) != FLAGS.ROWS[at + 2] or flags != FLAGS.ROWS[at + 3] or int(row.ServerLimitSetID) != FLAGS.ROWS[at + 4]:
			mismatches.append(FLAGS.ROWS[at])
			if mismatches.size() > 5: break
	check(mismatches.is_empty(), "quest_view_flags523 equals QuestView for every quest: " + str(mismatches))
	var levels: Array = []
	for at: int in range(0, FLAGS.CHAPTERS.size(), 4):
		var level: Dictionary = ROWS.row("QuestLevel", FLAGS.CHAPTERS[at])
		levels.append(not level.is_empty() and int(level.MinLevel) == FLAGS.CHAPTERS[at + 1] and int(level.MaxLevel) == FLAGS.CHAPTERS[at + 2] and int(level.DescID) == FLAGS.CHAPTERS[at + 3])
	check(not levels.has(false), "chapters equal QuestLevel: " + str(levels))

func window_point(control: Control) -> Vector2:
	return root.get_final_transform() * (control.get_global_transform_with_canvas() * (control.size * 0.5))

func touch(control: Control) -> void:
	var at: Vector2 = window_point(control)
	var down := InputEventScreenTouch.new(); down.index = 0; down.pressed = true; down.position = at
	Input.parse_input_event(down)
	await frames(2)
	var up := InputEventScreenTouch.new(); up.index = 0; up.pressed = false; up.position = at
	Input.parse_input_event(up)
	await frames(4)

## The input area of chapter `id`'s visible button (Btn_Normal or Btn_Pressed).
func chapter_button(window: RefCounted, id: int) -> Control:
	var list: Node = window._page.source_nodes.get(WINDOW.CHAPTER_LIST) if is_instance_valid(window._page) else null
	var content: Node = list.get_meta("source_list_content") if is_instance_valid(list) and list.has_meta("source_list_content") else null
	if content == null: return null
	var index: int = -1
	for at: int in window._chapter_rows.size():
		if int(window._chapter_rows[at].id) == id: index = at
	if index < 0 or index >= content.get_child_count(): return null
	var scene: Node = content.get_child(index)
	for offset: int in [WINDOW.CHAPTER.normal, WINDOW.CHAPTER.pressed]:
		var node: Node = scene.source_nodes.get(offset)
		if is_instance_valid(node) and node.is_visible_in_tree() and node.has_meta("source_button"):
			var area: Variant = node.get_meta("source_button").get("_input_area")
			if area is Control: return area
	return null

## Every listed quest of `chapter` on the 메인 tab, from text_page alone.
func expected_rows(world: Node, window: RefCounted, chapter: int) -> Array[String]:
	var service: Variant = world.quest_service
	var class_id: int = int(service.source.class_ids.get(str(world.job_class), -1))
	var ids: Array[String] = []
	var pages: int = int(service.text_page(int(world.level), "main", 0, 60, "", "all", -1, class_id).pages)
	for page: int in pages:
		for row: Dictionary in service.text_page(int(world.level), "main", page, 60, "", "all", -1, class_id).rows:
			if WINDOW._quest_chapter(int(row.source_id)) == chapter and window._listed(world, int(row.source_id), bool(row.completed)): ids.append(str(row.id))
	return ids

func shown_ids(window: RefCounted) -> Array[String]:
	var ids: Array[String] = []
	for row: Dictionary in window._quest_rows: ids.append(str(row.id))
	return ids

func runtime() -> void:
	index_matches_archive()
	root.size = Vector2i(2048, 919)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main new character (기사)"): return
	await frames(10)
	world.hud.open_quests()
	await frames(4)
	var shown: Dictionary = QUEST_WINDOW.opened(world)
	if not check(shown.get("kind", "") == "original", "the original Quest_All window opens"): return
	var window: RefCounted = shown.window
	# 메인 tab: QuestLevel chapters 1, 2, 3, 4 and 6 (no 메인 quest is in band 5).
	var labels: Array = []
	var locks: Array = []
	for chapter: Dictionary in window._chapter_rows:
		labels.append(str(chapter.label)); locks.append(bool(chapter.locked))
		check(bool(chapter.locked) == (int(world.level) < int(chapter.min)), "chapter %d locked below its MinLevel %d" % [int(chapter.id), int(chapter.min)])
	evidence["main_chapters"] = labels
	evidence["level"] = world.level
	check(labels == ["1~30 LV", "31~40 LV", "41~50 LV", "51~60 LV", "71~80 LV"], "메인 chapter buttons carry the QuestLevel DescID texts: " + str(labels))
	var buttons: int = 0
	for chapter: Dictionary in window._chapter_rows:
		if chapter_button(window, int(chapter.id)) != null: buttons += 1
	check(buttons == window._chapter_rows.size(), "one Quest_List_Button per chapter in Nd_Button (%d)" % buttons)
	# Opened on the chapter where the story continues (acceptable quests).
	var first: Array[String] = shown_ids(window)
	var open: int = 0
	for row: Dictionary in window._quest_rows: if bool(row.get("available", false)): open += 1
	evidence["opened_chapter"] = [window._chapter, first.size(), open]
	check(window._chapter == 1 and open >= 1, "the window opens on chapter 1 with its acceptable quests: " + str(evidence.opened_chapter))
	var expected: Array[String] = expected_rows(world, window, 1)
	var same_set: bool = first.size() == expected.size()
	for id: String in expected: if not first.has(id): same_set = false
	check(same_set and first.size() > 60, "chapter 1 lists all %d of its quests (no 60-row cut)" % expected.size())
	# A touch on 31~40 LV lists that chapter.
	var second: Control = chapter_button(window, 2)
	if check(second != null, "31~40 LV button is touchable"):
		await touch(second)
		var listed: Array[String] = shown_ids(window)
		var want: Array[String] = expected_rows(world, window, 2)
		var all_two: bool = true
		for id: String in listed: if WINDOW._quest_chapter(int(id.trim_prefix("m523:quest:"))) != 2: all_two = false
		evidence["chapter_2"] = [window._chapter, listed.size(), want.size()]
		check(window._chapter == 2 and listed.size() == want.size() and all_two and listed.size() > 0, "a touch on 31~40 LV lists exactly its quests: " + str(evidence.chapter_2))
	# A locked chapter does not open.
	var locked: Control = chapter_button(window, 6)
	if check(locked != null, "71~80 LV button is shown"):
		var before: Array[String] = shown_ids(window)
		await touch(locked)
		check(window._chapter == 2 and shown_ids(window) == before, "a touch on locked 71~80 LV changes nothing")
	# 업적: bHideUntilGetReward achievements stay out until done; no tab
	# lists another server's quest.
	var hidden: Array = []
	var other_server: Array = []
	for category: String in ["main", "common", "achievement"]:
		window._select_category(category)
		await frames(2)
		for chapter: Dictionary in (window._chapter_rows if not window._chapter_rows.is_empty() else [{"id":0,"locked":false}]):
			if bool(chapter.locked): continue
			if int(chapter.id) > 0: window._select_chapter(int(chapter.id))
			for row: Dictionary in window._rows():
				var flags: PackedInt32Array = FLAGS.of(int(row.source_id))
				if flags.is_empty(): continue
				if (flags[2] & FLAGS.HIDE_UNTIL_REWARD) != 0 and not bool(row.completed): hidden.append(row.source_id)
				if flags[3] in [782, 921, 1254, 1304, 1622]: other_server.append(row.source_id)
	# Those quests exist on these tabs (the checks below are not vacuous).
	var candidates: Array = [0, 0]
	for quest: Dictionary in world.quest_service.quests:
		if not quest.has("source_id") or str(quest.get("category", "")) not in ["main", "common", "achievement"]: continue
		var flags: PackedInt32Array = FLAGS.of(int(quest.source_id))
		if flags.is_empty(): continue
		if (flags[2] & FLAGS.HIDE_UNTIL_REWARD) != 0: candidates[0] += 1
		if flags[3] in [782, 921, 1254, 1304, 1622]: candidates[1] += 1
	evidence["candidates"] = candidates
	check(candidates[0] > 0 and candidates[1] > 0, "hidden and other-server quests exist on these tabs: " + str(candidates))
	evidence["hidden_listed"] = hidden
	evidence["other_server_listed"] = other_server
	check(hidden.is_empty(), "bHideUntilGetReward achievements are not listed before they are done")
	check(other_server.is_empty(), "quests of sets 782/921/1254/1304/1622 (no KR 1 row) are not listed")
	await reward_popup_covers(world, window)
	await detail_and_press(world, window)
	await mission_press(world, window)
	window.close()
	world.queue_free()
	await frames(4)

func reward_popup_covers(world: Node, window: RefCounted) -> void:
	var ui: Node = world.hud.original_main_ui_controller
	window._select_category("common")
	await frames(3)
	check(window._reward_info(26).get("ok", false) and ui.item_tooltip_is_open(), "the reward popup opens (아데나 #26)")
	window._select_category("common")
	await frames(3)
	var panel: Rect2 = ui.item_tooltip()._closer.panel_rect()
	var covered: Control = null
	for area: Control in receive_areas(window):
		if panel.has_point(area.get_global_transform_with_canvas() * (area.size * 0.5)) and covered == null: covered = area
	if not check(covered != null, "the popup covers a 보상 받기 button"): return
	var listed: Array = [window._selected_id, shown_ids(window)]
	await touch(covered)
	check(ui.item_tooltip_is_open() and [window._selected_id, shown_ids(window)] == listed, "a touch on the popup stays the popup's; the covered 보상 받기 does nothing")
	var tab: Control = null
	for node: Node in window._scene.source_nodes.values():
		if is_instance_valid(node) and node is CanvasItem and node.is_visible_in_tree() and node.has_meta("source_button"):
			var area: Variant = node.get_meta("source_button").get("_input_area")
			var action: Callable = node.get_meta("source_button").get("_activation")
			if area is Control and action.get_method() == &"_select_category" and action.get_bound_arguments() == ["main"]: tab = area
	if not check(tab != null, "the 메인 tab is touchable"): return
	await touch(tab)
	check(window._category == "main" and not ui.item_tooltip_is_open(), "a touch on another tab changes the page and closes the popup")

func slot_shown(window: RefCounted, index: int) -> Array:
	var slot: Dictionary = window._page.project_player([int(window._layout.slots), WINDOW.REWARD_SLOTS[index]])
	var amount: Node = slot.player.source_nodes[WINDOW.SLOT_AMOUNT]
	return [slot.player.source_nodes[WINDOW.SLOT_ICON].visible, amount.get_meta("source_text").original_options.text if amount.visible else ""]

func shown_text(window: RefCounted, key: String) -> String:
	return "\n".join(window._page.source_nodes[int(window._layout[key])].get_meta("source_text").source_lines)

func detail_and_press(world: Node, window: RefCounted) -> void:
	# The non-item rewards' pictures come from their own rows: RewardClassID is the Icon row.
	check(int(ROWS.row("Icon", 281).get("AssetID", 0)) == WINDOW.REWARD_ASSETS.Exp and int(ROWS.row("Icon", 1859).get("AssetID", 0)) == WINDOW.REWARD_ASSETS.Einasad, "experience and blessing pictures are the Icon rows of their rewards")
	window._select_category("main")
	await frames(3)
	var scene: Node = window._scene
	for offset: int in [27408, 26556, 21668, 17900, 14144, WINDOW.TAB_NEW.main]:
		check(scene.source_nodes.has(offset) and scene.source_nodes[offset].is_visible_in_tree(), "tab art #%d is drawn" % offset)
	check(not scene.source_nodes[WINDOW.TAB_NEW.mission].visible, "no new mark on 미션 without a finished mission")
	var move: Node = scene.source_nodes.get(WINDOW.CLAN_MOVE)
	check(move != null and move.is_visible_in_tree(), "혈맹 바로가기 is shown")
	# First row and chapter button start at the top edge of their lists.
	check(is_equal_approx(window._row_y(0), 40.0 - WINDOW.LIST_SIZE.y), "the first row's panel starts at the list's top")
	# The story is the quest's own text; experience has its picture and amount.
	window._select_quest("m523:quest:236")
	await frames(3)
	check(shown_text(window, "story").replace("\n", "").begins_with("글루딘 선착장의 글로우에게"), "the detail shows QuestView's story: " + shown_text(window, "story"))
	check(slot_shown(window, 0) == [true, "10,798"], "the experience reward has its picture and amount: " + str(slot_shown(window, 0)))
	# A press keeps the scene and the rows it does not touch.
	var others: Array = [window._row_scenes[3], window._row_scenes[4]]
	window._select_quest(str(window._quest_rows[1].id))
	await frames(3)
	check(window._scene == scene and window._row_scenes[3] == others[0] and window._row_scenes[4] == others[1] and window._row_scenes[1].get_meta("selected") and not window._row_scenes[0].get_meta("selected"), "selecting a quest changes only the two rows")
	check(window._row_scenes[1].source_nodes.has(3972) and not window._row_scenes[0].source_nodes.has(3972), "Fx_Quest_Select marks the selected row only")
	var claimed: String = str(window._quest_rows[1].id)
	var next_id: String = str(window._quest_rows[2].id)
	var third: Node = window._row_scenes[2]
	window._receive(claimed)
	await frames(4)
	var place: int = shown_ids(window).find(next_id)
	check(world.quest_service.claimed.has(claimed) and window._scene == scene and window._row_scenes.get(place) == third and is_equal_approx(third.position.y, window._row_y(place)) and shown_ids(window).find(claimed) > 6, "a claimed quest leaves its place; the row after it keeps its nodes at its new place")
	# A missing prerequisite is named by its title, not its number.
	var title: String = str(world.quest_service.index["m523:quest:264"].title)
	check(window._named_prerequisite("선행 퀘스트 264 필요") == "선행 퀘스트 '%s' 필요" % title, "the prerequisite is named: " + title)
	# 업적: its own page without the chapter plate, card rewards of this class.
	window._select_category("achievement")
	await frames(3)
	check(window._layout.member == WINDOW.TAB_ACHIEVEMENT and window._scene.source_nodes.has(WINDOW.ACHIEVEMENT_PROJECT) and not window._scene.source_nodes.has(WINDOW.MAIN_PROJECT), "업적 uses Quest_Tab_Achievement")
	window._select_quest("m523:quest:60251")
	await frames(3)
	check(range(4).map(func(at: int) -> Array: return slot_shown(window, at)) == [[true, "1"], [true, "1"], [true, "1"], [false, ""]], "10 레벨 달성 shows this class's three cards")

func mission_press(world: Node, window: RefCounted) -> void:
	window._select_category("mission")
	await frames(3)
	var page: RefCounted = window._routine_page
	var scene: Node = window._scene
	var reward: Dictionary = page._slot_reward(page._complete.rewards)
	var at: Dictionary = page.RoutineTree.locate(page._root, page._out, "Nd_Achieve/Common_Slim_ItemSlot/Sp_IconSample")
	check(reward.kind == "blessing" and at.player.source_nodes[at.offset].visible, "일간 미션 달성 shows its blessing reward")
	check(at.player.source_nodes[6880].visible and at.player.source_nodes[6880].get_meta("source_text").original_options.text == str(int(reward.amount)), "and its amount")
	page._select_type(5)
	await frames(2)
	check(window._scene == scene and page._type == 5 and page._row_scenes.size() == world.routines.missions_of(5).size(), "another mission type changes the rows, not the window")

func receive_areas(window: RefCounted) -> Array[Control]:
	var areas: Array[Control] = []
	for scene: Node in window._rows_content.get_children():
		for node: Variant in scene.source_nodes.values():
			if not is_instance_valid(node) or not node.has_meta("source_button"): continue
			var button: Node = node.get_meta("source_button")
			if (button.get("_activation") as Callable).get_method() == &"_receive": areas.append(button.get("_input_area"))
	return areas

func run() -> void:
	rules()
	var installed: bool = not ROWS.not_installed()
	if installed: await runtime()
	print("QUEST_WINDOW_CHAPTERS523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "QuestView index against the archive and chapter touches on actual Main")))
	quit(0 if failures.is_empty() else 1)
