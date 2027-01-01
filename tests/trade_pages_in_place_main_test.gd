extends SceneTree
## 거래소: picking an item, 뒤로, the name search, 검색 조건 and the class
## buttons change only their own page of the open window (phone 523.2576: every
## such press built the whole window again, up to 434 ms).
## Actual Main with the 523 pack. The same presses are made twice, once as they
## are and once with the whole window built again after each: every visible
## node (place, text, picture, touch) is the same. A closed popup is taken out
## of the window again.
## Without the pack only the page rules are checked (partial marker).
const MARK := "TRADE_PAGES_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var win: Object

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRADE_PAGES_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func run() -> void:
	page_rules()
	var ran: bool = false
	if PRESENCE.definitions(): ran = await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "exchange pages on actual Main")))
	quit(0 if failures.is_empty() else 1)

func page_rules() -> void:
	var frame: Dictionary = {}
	var spec: Dictionary = {"Btn_Close": {}, WINDOW.PAGE_ITEMS: {"visible": true}, WINDOW.PAGE_ITEMS + "/Btn_Reset": {}, WINDOW.PAGE_CLASS: {"visible": true}, WINDOW.PAGE_CLASS + "/Nd/A": {}, WINDOW.PAGE_KEYPAD + "/B": {}}
	var pages: Dictionary = WINDOW._by_page(spec, frame)
	check(frame.keys() == ["Btn_Close"], "the frame keeps what is in no page: %s" % str(frame.keys()))
	check(pages[WINDOW.PAGE_ITEMS].keys() == [WINDOW.PAGE_ITEMS + "/Btn_Reset"], "the class buttons are not rules of the page around them: %s" % str(pages[WINDOW.PAGE_ITEMS].keys()))
	check(pages[WINDOW.PAGE_CLASS].size() == 1 and pages[WINDOW.PAGE_KEYPAD].size() == 1 and pages[WINDOW.PAGE_FILTER].is_empty(), "each page has its own")

## Everything a player sees or can touch, without the order of the nodes.
func visible_nodes() -> Array[String]:
	var out: Array[String] = []
	var stack: Array[Node] = [win._scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.is_queued_for_deletion() or (node is CanvasItem and not (node as CanvasItem).visible): continue
		stack.append_array(node.get_children())
		var line: String = ""
		if node.has_meta("source_text"): line += " text=" + str(node.get_meta("source_text").original_options.get("text", ""))
		# An animated icon shows another frame each time: only that it is there.
		if node is Sprite2D and (node as Sprite2D).texture != null: line += " picture=" + str((node as Sprite2D).texture.get_size())
		if node is Control: line += " touch=" + str((node as Control).size) + str((node as Control).mouse_filter)
		if line.is_empty() or node.has_meta("source_asset_scene"): continue
		var at: Transform2D = (node as CanvasItem).get_global_transform()
		var z: int = 0
		var up: Node = node
		while up is CanvasItem:
			z += (up as CanvasItem).z_index
			up = up.get_parent()
		out.append("%s (%.2f,%.2f) z%d%s" % [node.name if not str(node.name).begins_with("@") else node.get_class(), at.origin.x, at.origin.y, z, line])
	out.sort()
	return out

func presses() -> Array:
	var tops: Array = win.market.categories()
	var child: int = int(tops[0].children[1].id)
	return [
		["top", func() -> void: win._top_pressed(int(tops[0].id))],
		["category", func() -> void: win._category_pressed(child)],
		["item", func() -> void: win._item_pressed(int(win._view.items[0].item_class_id))],
		["sort", func() -> void: win._sort_pressed(1)],
		["back", func() -> void: win._back_to_items()],
		["item with a craft", func() -> void: win._item_pressed(crafted())],
		["category from offers", func() -> void: win._category_pressed(child)],
		["classes", func() -> void: win._toggle_class()],
		["class", func() -> void: win._choose_class(142)],
		["classes again", func() -> void: win._toggle_class()],
		["every class", func() -> void: win._choose_class(0)],
		["conditions", func() -> void: win._open_filter()],
		["condition", func() -> void: win._filter_toggle("grades", 2)],
		["conditions left", func() -> void: win._close_popup()],
		["conditions again", func() -> void: win._open_filter()],
		["two grades", func() -> void: win._filter_toggle("grades", 1); win._filter_toggle("grades", 2)],
		["applied", func() -> void: win._filter_apply()],
		["offers of a condition", func() -> void: if not win._view.items.is_empty(): win._item_pressed(int(win._view.items[0].item_class_id))],
		["conditions over offers", func() -> void: win._open_filter()],
		["no conditions", func() -> void: win._filter_reset(); win._filter_apply()],
		["name search", func() -> void: win._open_keypad()],
		["name search left", func() -> void: win._close_popup()],
		["named", func() -> void: win._open_keypad(); win._editor.text = "검"; win._apply_query()],
		["offers of a name", func() -> void: win._item_pressed(int(win._view.items[1].item_class_id))],
		["top from offers", func() -> void: win._top_pressed(int(tops[0].id))],
		["no such name", func() -> void: win._open_keypad(); win._editor.text = "없는이름"; win._apply_query()],
		["reset", func() -> void: win._reset_search()],
	]

func crafted() -> int:
	for row: Dictionary in win._view.items:
		if not win._craft_links(int(row.item_class_id)).is_empty(): return int(row.item_class_id)
	return int(win._view.items[0].item_class_id)

func press_all(whole: bool) -> Array:
	win.conditions = WINDOW.default_conditions()
	win.query = ""; win.category = 0; win.open_top = 0; win.sort_key = 0; win.sort_up = true; win.class_filter = 0
	w.hud.open_frozen_exchange()
	var seen: Array = []
	for press: Array in presses():
		var scene: Node2D = win._scene
		(press[1] as Callable).call()
		if whole: win._stage()
		else: check(win._scene == scene, "%s: the window stays" % press[0])
		await frames(2)
		if win.popup == "keypad": check(is_instance_valid(win._editor) and win._editor.visible, "%s: the name can be typed" % press[0])
		seen.append(visible_nodes())
		if not whole and win.popup.is_empty():
			var left: Array = WINDOW.POPUP_PAGES.filter(func(page: String) -> bool:
				var at: Dictionary = win._locate(win._scene, win._out, page)
				return at.get("ok", false) and not (win.choosing_class and page == WINDOW.PAGE_CLASS) and (at.player.source_nodes[at.offset] as Node).get_child_count() > 0)
			check(left.is_empty(), "%s: closed popups left the window: %s" % [press[0], str(left)])
	win._close_requested()
	await frames(3)
	return seen

func on_main() -> bool:
	root.size = Vector2i(2000, 897)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main"): return false
	w.set_process(false)
	await frames(10)
	w.hud.open_frozen_exchange()
	win = w.hud.original_main_ui_controller.feature_window("trade")
	if not check(win != null and win.is_open(), "the original exchange opens"): return false
	win._close_requested()
	await frames(2)
	var changed: Array = await press_all(false)
	var built: Array = await press_all(true)
	var names: Array = presses().map(func(press: Array) -> String: return press[0])
	for index: int in names.size():
		var only: Array = changed[index].filter(func(line: String) -> bool: return line not in built[index])
		var missing: Array = built[index].filter(func(line: String) -> bool: return line not in changed[index])
		check(changed[index] == built[index], "%s: what is shown is a new window's: +%s -%s" % [names[index], str(only.slice(0, 4)), str(missing.slice(0, 4))])
	evidence["shown"] = changed.map(func(lines: Array) -> int: return lines.size())
	w.queue_free()
	await frames(3)
	return true
