extends SceneTree
## 몬스터 도감 등급 / 대표 몬스터 (source_main_monsterbook_window) on actual
## Main with the private 523 pack and the main UI pack:
## - Nd_Grade/ListView_Grade draws one original MonsterBook_Class row per
##   grade (전체 + Grade.ID 32/5/4/3/2/1). The prefab's Node_* texts equal the
##   Grade table names (Grade.DescID), and a real tap on a grade checkbox
##   filters the book list by MonsterBook.GradeID.
## - The story page's Nd_MonsterList draws MonsterBook_MonsterList rows from
##   NpcGroup -> NpcRepresentativeSpawnView -> NpcSpawnPackTerritory ->
##   Territories (오만의 탑 1층 토벌자: every row in 오만의 탑 1층); a long
##   list mounts only the rows in view.
## - 도감 컬렉션 hides the grade list.
## Without the private pack only the static grade filter is checked.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BOOK = preload("res://scripts/ui/original_ui/source_main_monsterbook_window.gd")
## [시즌22] 오만의 탑 1층 토벌자 / [시즌22][일일] 특수 던전 토벌자.
const TOWER_BOOK: int = 5693
const LONG_BOOK: int = 6013
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var hud: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SOURCE_MONSTERBOOK_GRADE_FAIL ", label)
	return ok

func frames(n: int) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 12; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap_meta(node: Node, meta: String) -> bool:
	if not is_instance_valid(node) or not node.has_meta(meta): return false
	var area: Control = node.get_meta(meta)._input_area
	if not is_instance_valid(area) or not area.is_visible_in_tree(): return false
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(3)
	return true

func kit_node(window: RefCounted, suffix: String) -> Node:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok", false) else null

func visible_node(node: Node) -> bool:
	return is_instance_valid(node) and node.is_visible_in_tree()

func find_scenes(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	if node == null or not node.has_meta("source_list_content"): return result
	for child: Node in node.get_meta("source_list_content").get_children():
		if "source_nodes" in child: result.append(child)
	return result

## Visible Text nodes of a row scene, by original name.
func row_texts(scene: Node) -> Dictionary:
	var texts: Dictionary = {}
	for node: Node in scene.source_nodes.values():
		if is_instance_valid(node) and node.has_meta("source_text") and node.is_visible_in_tree():
			texts[str(node.name)] = str(node.get_meta("source_text").original_options.text)
	return texts

func run() -> void:
	var books: Array = [{"ID": 1, "GradeID": 1}, {"ID": 2, "GradeID": 32}, {"ID": 3, "GradeID": 32}]
	check(BOOK.grade_books(books, 0).size() == 3 and BOOK.grade_books(books, 32).size() == 2 and BOOK.grade_books(books, 5).is_empty(), "grade_books filters by MonsterBook.GradeID (0 = 전체)")
	check(BOOK.GRADE_ORDER.size() == BOOK.GRADE_NODES.size(), "every grade row has a prefab label node")
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", true)
	if not SOURCE.not_installed():
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000.0
		hud = w.hud
		root.size = Vector2i(2048, 919)
		if check(QA.enter_game(w, "기사"), "actual Main entry"):
			for i: int in 120:
				if hud.get("original_main_ui_controller") != null: break
				await process_frame
			await frames(8)
			w.set_process(false)
			w.player.set_physics_process(false)
			await grades_and_monsters()
		w.queue_free()
		await frames(4)
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", false)
	print("SOURCE_MONSTERBOOK_GRADE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not SOURCE.not_installed(), "monster book grades and representative monsters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func book_window() -> RefCounted:
	return hud.original_main_ui_controller._feature_windows.get("monsterbook")

func grades_and_monsters() -> void:
	var service: Object = w.monsterbook523
	if not check(service.loaded(), "the 523 monster book definitions load"): return
	hud.open_monsterbook523()
	await frames(3)
	var window: RefCounted = book_window()
	if not check(window != null and window.is_open(), "the original monster book opens from the HUD"): return
	var P: String = BOOK.P
	if not check(window.rows_available(), "MonsterBook_Class / MonsterBook_MonsterList are readable (main or complete pack)"): return
	var filled: Dictionary = window.last_result.get("filled", {})
	check(int(filled.get("grades", 0)) == BOOK.GRADE_ORDER.size() and visible_node(kit_node(window, P + "Nd_Grade")), "Nd_Grade draws one MonsterBook_Class row per grade: " + str(filled))
	# Each row shows only its own grade label; the prefab text is the Grade
	# table's name (spaces aside).
	var rows: Array[Node] = find_scenes(kit_node(window, P + "Nd_Grade/ListView_Grade"))
	var labels: Array[String] = []
	for scene: Node in rows:
		var texts: Array = row_texts(scene).values()
		labels.append(str(texts[0]).replace(" ", "") if texts.size() == 1 else "?%d" % texts.size())
	evidence["grade_labels"] = labels
	var named: bool = labels.size() == BOOK.GRADE_ORDER.size()
	for index: int in mini(labels.size(), BOOK.GRADE_ORDER.size()):
		var id: int = BOOK.GRADE_ORDER[index]
		var expected: String = "전체" if id == 0 else BOOK._source_text(int(BOOK._source_row("Grade", id).get("DescID", 0)))
		if labels[index] != expected: named = false
	check(named, "each grade row shows its Grade.DescID name: " + str(labels))
	# A real tap on the grade of the tower book.
	var tower: Dictionary = service.row("MonsterBook", TOWER_BOOK)
	var tower_grade: int = int(tower.get("GradeID", 0))
	var index: int = BOOK.GRADE_ORDER.find(tower_grade)
	if not check(index > 0 and index < rows.size(), "the tower book's grade has a row: %d" % tower_grade): return
	var box: Node = null
	for node: Node in rows[index].source_nodes.values():
		if is_instance_valid(node) and node.has_meta("source_checkbox"): box = node
	check(await tap_meta(box, "source_checkbox"), "a grade checkbox takes a real tap")
	await frames(2)
	window = book_window()
	var only: bool = window.grade == tower_grade and not window._books.is_empty()
	for book: Dictionary in window._books:
		if int(book.get("GradeID", 0)) != tower_grade: only = false
	check(only, "the tapped grade lists only its books: grade %d, %d books" % [window.grade, window._books.size()])
	var on_label: bool = false
	for node: Node in find_scenes(kit_node(window, P + "Nd_Grade/ListView_Grade"))[index].source_nodes.values():
		if is_instance_valid(node) and str(node.name).ends_with("_On") and node.is_visible_in_tree(): on_label = true
	check(on_label, "the tapped grade row draws its _On label")
	# 대표 몬스터 on the story page of 오만의 탑 1층 토벌자.
	window._select(TOWER_BOOK)
	window._toggle_story()
	await frames(2)
	window = book_window()
	var monsters: Array = window.representative_monsters(TOWER_BOOK)
	evidence["tower_monsters"] = monsters.slice(0, 3)
	var places: Dictionary = {}
	for row: Dictionary in monsters:
		places[str(row.place)] = true
		if int(row.level) <= 0 or str(row.name).is_empty(): places["invalid"] = true
	check(monsters.size() >= 5 and places.keys() == ["오만의 탑 1층"], "오만의 탑 1층 토벌자 lists its monsters in 오만의 탑 1층: %d %s" % [monsters.size(), str(places.keys())])
	check(visible_node(kit_node(window, P + "Nd_Story/Nd_MonsterList")) and int(window.last_result.get("filled", {}).get("monsters", 0)) == monsters.size(), "the story page shows Nd_MonsterList: " + str(window.last_result.get("filled", {})))
	var drawn: Array[Node] = find_scenes(kit_node(window, P + "Nd_Story/Nd_MonsterList/ListView_MonsterList"))
	var first: Dictionary = row_texts(drawn[0]) if not drawn.is_empty() else {}
	evidence["first_row"] = first
	check(not monsters.is_empty() and first.get("Label_Name") == str(monsters[0].name) and first.get("Label_Lv") == "Lv.%d" % int(monsters[0].level) and first.get("Label_Place") == str(monsters[0].place), "the first MonsterBook_MonsterList row shows name / Lv / place: " + str(first))
	# A long list mounts only the rows in view.
	var long_book: Dictionary = service.row("MonsterBook", LONG_BOOK)
	var long_rows: Array = window.representative_monsters(LONG_BOOK)
	window.grade = int(long_book.get("GradeID", 0))
	window._select(LONG_BOOK)
	var started: int = Time.get_ticks_usec()
	window._toggle_story()
	evidence["long_story_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	await frames(2)
	window = book_window()
	var mounted: int = find_scenes(kit_node(window, P + "Nd_Story/Nd_MonsterList/ListView_MonsterList")).size()
	evidence["long"] = {"rows": long_rows.size(), "mounted": mounted}
	check(long_rows.size() > 40 and mounted > 0 and mounted < long_rows.size(), "a long monster list mounts only the rows in view: %d of %d" % [mounted, long_rows.size()])
	window._toggle_story()
	await frames(2)
	# 도감 컬렉션 hides the grade list.
	window = book_window()
	check(await tap_meta(kit_node(window, "Nd_Change_Tab/Btn_MonsterCollection_Off"), "source_button"), "도감 컬렉션 takes a real tap")
	await frames(2)
	window = book_window()
	check(window.page == "collection" and not visible_node(kit_node(window, P + "Nd_Grade")), "도감 컬렉션 hides the grade list")
	var started_open: int = Time.get_ticks_usec()
	window._select_page("basic")
	evidence["basic_restage_ms"] = (Time.get_ticks_usec() - started_open) / 1000.0
	# Without the row members (no complete pack) the grade list stays hidden
	# and every book is listed (A/B restage cost).
	if not window._pack.manifest.get("scenes", {}).has(BOOK.GRADE_ROW):
		var kept: RefCounted = window._rows_pack
		window._rows_pack = null
		started_open = Time.get_ticks_usec()
		window._select_page("mission")
		window._select_page("basic")
		evidence["basic_restage_without_rows_ms"] = (Time.get_ticks_usec() - started_open) / 1000.0
		window.grade = 0
		started_open = Time.get_ticks_usec()
		window._rows_pack = kept
		window._select_page("mission")
		window._select_page("basic")
		evidence["basic_restage_with_rows_ms"] = (Time.get_ticks_usec() - started_open) / 1000.0
		window._rows_pack = null
		window.grade = 32
		window._stage()
		check(not window.rows_available() and window.grade == 0 and not visible_node(kit_node(window, P + "Nd_Grade")) and int(window.last_result.get("filled", {}).get("grades", -1)) == 0, "without the row members the grade list stays hidden and every grade is listed")
		window._rows_pack = kept
	window.close()
