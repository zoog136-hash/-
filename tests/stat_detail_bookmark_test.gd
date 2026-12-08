extends SceneTree
## 상세 능력치 즐겨찾기 (CharacterInfo_StatInfo_Detail, user 2026-12-07
## "세부 UI까지 전부 적용해"): each line's Btn_CheckBox and each card's
## Btn_AllCheckBox star stat keys kept in ui_preferences; Btn_BookMarkOff /
## On show only the starred lines with the (n/50) count.
##   godot --headless --path <repo> --script res://tests/stat_detail_bookmark_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real taps
## Writes a save: runs isolated with a private HOME.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_stat_detail_window.gd")
const ROOT := "UI/FloatingUi/CharacterInfo_StatInfo_Detail.csb"
const CARD := "UI/FloatingUi/CharacterInfo_StatInfo_Detail_List.csb"
const LINE := "UI/FloatingUi/CharacterInfo_StatInfo_Detail_Text.csb"
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("STAT_DETAIL_BOOKMARK_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Dictionary = WINDOW.groups({"melee_damage":12,"melee_critical":3,"max_hp":500,"attack_interval":0.75,"stun_resistance":4})
	check(model.left[0].keys == ["melee_damage","melee_critical"] and model.right[0].keys == ["attack_interval","stun_resistance"], "every line carries its stat key")
	var only: Dictionary = WINDOW.starred(model, ["melee_critical","stun_resistance"])
	check(only.left.size() == 1 and only.left[0].rows == [["근거리 치명타","3%"]] and only.right[0].rows == [["스턴 내성","4"]], "the filter keeps only starred lines")
	check(WINDOW.starred(model, []).left.is_empty() and WINDOW.starred(model, []).right.is_empty(), "nothing starred, no cards")
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real(base)
	print("STAT_DETAIL_BOOKMARK_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "starred stat detail on the original window")))
	quit(0 if failures.is_empty() else 1)

func frames(n: int) -> void:
	for i: int in n: await process_frame

func visible_named(node: Node, scene: String, name: String, out: Array[Node]) -> void:
	if node.has_meta("original_ui_source") and str(node.name) == name and str(node.get_meta("original_ui_source").get("scene", "")) == scene and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): out.append(node)
	for child: Node in node.get_children(): visible_named(child, scene, name, out)

func named(scene: String, name: String) -> Array[Node]:
	var out: Array[Node] = []
	visible_named(root, scene, name, out)
	return out

func center_of(node: Node) -> Vector2:
	var queue: Array[Node] = [node]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		var area: Variant = n.get("_input_area")
		if area is Control and is_instance_valid(area): return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
		queue.append_array(n.get_children())
	return Vector2(-1, -1)

func tap(node: Node) -> void:
	var at: Vector2 = center_of(node)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

## The visible (n/50) count (only one of the On/Off buttons is shown).
func count_text() -> String:
	for node: Node in named(ROOT, "Label_StatNum"):
		var label: Variant = node.get_meta("source_text") if node.has_meta("source_text") else null
		if label == null:
			for child: Node in node.get_children():
				if child.has_meta("source_text"): label = child.get_meta("source_text")
		if label != null: return str(label.original_options.get("text", ""))
	return ""

func line_count() -> int:
	return named(LINE, "Text_Stat").size()

func _real(base: String) -> void:
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1500:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the original main UI is bound")
	if not is_instance_valid(controller):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await frames(20)
	world.set("save_timer", -100000)
	world.ui_preferences.erase(WINDOW.BOOKMARK_KEY)
	hud.call("open_detailed_status")
	await frames(10)
	check(controller.stat_detail_window_is_open(), "상세 능력치 opens")
	var all_lines: int = line_count()
	check(all_lines > 2, "the window lists stat lines")
	var off: Array[Node] = named(ROOT, "Btn_BookMarkOff")
	check(off.size() == 1 and named(ROOT, "Btn_BookMarkOn").is_empty(), "Btn_BookMarkOff is drawn, On hidden")
	var stars: Array[Node] = named(LINE, "Btn_Normal")
	check(stars.size() == all_lines, "every line has its star")
	if stars.is_empty():
		world.free()
		return
	await tap(stars[0])
	await frames(3)
	var marks: Array = world.ui_preferences.get(WINDOW.BOOKMARK_KEY, [])
	check(marks.size() == 1, "a line star stores one stat key")
	check(count_text() == "(1/50)", "the count reads (1/50): " + count_text())
	check(named(LINE, "Btn_Enable").size() == 1, "the starred line shows Btn_Enable")
	var cards: Array[Node] = named(CARD, "Btn_Normal")
	check(not cards.is_empty(), "card Btn_AllCheckBox is drawn")
	if not cards.is_empty():
		await tap(cards[cards.size() - 1])
		await frames(3)
	var after_card: Array = world.ui_preferences.get(WINDOW.BOOKMARK_KEY, [])
	check(after_card.size() > 1, "a card star adds all its lines")
	var shown: int = named(LINE, "Btn_Enable").size()
	check(shown == after_card.size(), "every starred line shows Btn_Enable")
	await tap(named(ROOT, "Btn_BookMarkOff")[0])
	await frames(3)
	check(controller.stat_detail_window().filter_on() and named(ROOT, "Btn_BookMarkOn").size() == 1, "Btn_BookMarkOff turns the filter on")
	check(line_count() == after_card.size(), "only starred lines are listed")
	for node: Node in named(LINE, "Btn_Enable"):
		await tap(named(LINE, "Btn_Enable")[0])
		await frames(2)
	check((world.ui_preferences.get(WINDOW.BOOKMARK_KEY, []) as Array).is_empty() and line_count() == 0, "unstarring empties the filtered list")
	check(not named(ROOT, "Label_Notice_Left").is_empty(), "the empty filter shows the authored notice")
	await tap(named(ROOT, "Btn_BookMarkOn")[0])
	await frames(3)
	check(not controller.stat_detail_window().filter_on() and line_count() == all_lines, "Btn_BookMarkOn shows every line again")
	await tap(named(LINE, "Btn_Normal")[0])
	await frames(3)
	check(world._save_game(true) == OK, "the save writes")
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(disk is Dictionary and (disk.get("ui_preferences", {}).get(WINDOW.BOOKMARK_KEY, []) as Array).size() == 1, "stars are saved with the character")
	hud.call("_close_workspace")
	world.free()
	await frames(3)
