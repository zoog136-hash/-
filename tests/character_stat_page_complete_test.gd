extends SceneTree
## The original 스탯 정보 page shows its whole CharacterInfo_StatInfo tree
## (user 2026-12-07 "UI들 누락이 너무 많아 세부 UI까지 전부 적용해"): the
## StatInfo_Base frame, every stat plate, the LFE / DTH rows with their
## totals, the guide line, and a stat tap opens the original Nd_Stat_Detail
## card (title, value, the status sheet's lines for that stat) which the
## card's Btn_Close and a second tap close.
##   godot --headless --path <repo> --script res://tests/character_stat_page_complete_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real touches
const VIEW = preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const STAT := "UI/FloatingUi/CharacterInfo_StatInfo.csb"
const LINE := "UI/FloatingUi/CharacterInfo_StatInfo_Detail_Text.csb"
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CHARACTER_STAT_PAGE_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

class FakeSkills extends RefCounted:
	func stat(key: String) -> float: return 7.0 if key == "lfe" else 0.0

class FakeWorld extends Node:
	var original_skills = FakeSkills.new()

class FakeHud extends Node:
	var character_state: Dictionary = {"str":20,"dex":14,"con":16,"int":9,"wis":11,"cha":8,"combination_death_stat":3,
		"melee_damage":5,"melee_accuracy":4,"melee_critical":1.5,"ranged_damage":2,"ranged_accuracy":3,"ranged_critical":0.5,"ac":-10,"er":4}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_model()
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real_touches(base)
	print("CHARACTER_STAT_PAGE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original stat page touches on actual Main")))
	quit(0 if failures.is_empty() else 1)

## LFE / DTH totals and the sheet lines per stat, without the pack.
func _model() -> void:
	var world := FakeWorld.new()
	var hud := FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	check(VIEW.extra_stat_values(hud) == {"DTH":3,"LFE":7}, "LFE reads the original skills' lfe and DTH the combination death stat: " + str(VIEW.extra_stat_values(hud)))
	check(VIEW.stat_value(hud, "STR") == "20" and VIEW.stat_value(hud, "LFE") == "7" and VIEW.stat_value(hud, "DTH") == "3", "each row's value")
	var str_lines: Array = VIEW.stat_lines(hud, "STR")
	check(str_lines.size() == 3 and str(str_lines[0][1]) == "5", "STR lists the sheet's three melee lines: " + str(str_lines))
	check(VIEW.stat_lines(hud, "DEX").size() == 5, "DEX lists its five lines")
	check(VIEW.stat_lines(hud, "CHA").is_empty(), "CHA has no sheet lines (the card shows 세부 능력치 없음)")
	check(VIEW.elixir_count(hud).is_empty(), "no 엘릭서 count without the consumable service")
	check(VIEW.STAT_NODES.size() == 8, "all eight original stat rows are bound")
	world.free()

## --- Real touches on the installed pack ---------------------------------

func frames(n: int) -> void:
	for i: int in n: await process_frame

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func find_source(node: Node, scene: String, offset: int) -> Node:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if int(meta.get("node_offset", -1)) == offset and (scene.is_empty() or str(meta.get("scene", "")) == scene) and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_source(child, scene, offset)
		if found != null: return found
	return null

func center_of(node: Node) -> Vector2:
	var queue: Array[Node] = [node]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		var area: Variant = n.get("_input_area")
		if area is Control and is_instance_valid(area): return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
		queue.append_array(n.get_children())
	return Vector2(-1, -1)

func tap_source(scene: String, offset: int) -> bool:
	var node: Node = find_source(root, scene, offset)
	if node == null: return false
	await tap(center_of(node))
	return true

func text_of(node: Node) -> String:
	if node == null: return ""
	if node.has_meta("source_text"):
		var label: Variant = node.get_meta("source_text")
		if label != null and label.get("original_options") is Dictionary: return str(label.original_options.get("text", ""))
	for child: Node in node.get_children():
		var found: String = text_of(child)
		if not found.is_empty(): return found
	return ""

func line_texts(node: Node, out: Array[String]) -> void:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if str(meta.get("scene", "")) == LINE and int(meta.get("node_offset", -1)) == VIEW.LINE_LABEL and (node as CanvasItem).is_visible_in_tree(): out.append(text_of(node))
	for child: Node in node.get_children(): line_texts(child, out)

## Each visible line's label and value positions, in the ListView's own
## space (anchor 0.5, 1: x -90..90, y 0..150 downward), lie inside it.
func _lines_inside_list() -> bool:
	var list: Node = find_source(root, STAT, VIEW.STAT_DETAIL_LIST)
	if not list is CanvasItem: return false
	var inverse: Transform2D = (list as CanvasItem).get_global_transform_with_canvas().affine_inverse()
	var nodes: Array[Node] = []
	_line_nodes(root, nodes)
	if nodes.is_empty(): return false
	for node: Node in nodes:
		var at: Vector2 = inverse * (node as CanvasItem).get_global_transform_with_canvas().origin
		if at.x < -90.0 or at.x > 90.0 or at.y < 0.0 or at.y > 150.0:
			printerr("line outside list: ", at)
			return false
	return true

func _line_nodes(node: Node, out: Array[Node]) -> void:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if str(meta.get("scene", "")) == LINE and int(meta.get("node_offset", -1)) in [VIEW.LINE_LABEL, VIEW.LINE_VALUE] and (node as CanvasItem).is_visible_in_tree(): out.append(node)
	for child: Node in node.get_children(): _line_nodes(child, out)

func _real_touches(base: String) -> void:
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
	await frames(30)
	hud.call("_navigate", "character")
	await frames(5)
	check(controller.character_is_open(), "the menu's 캐릭터 tile opens the original window")
	check(await tap_source("", 9064) or find_source(root, STAT, 41648) != null, "the 스탯 정보 tab is tapped")
	await frames(5)
	if find_source(root, STAT, 41648) == null:
		var side: Node = hud.get("lineage_side_ui")
		if is_instance_valid(side): side.call("_show_stats_page")
		print("CHARACTER_STAT_PAGE_DEBUG ", controller.call("try_open_character_stats"))
	check(find_source(root, STAT, 41648) != null, "the original stats page is open")
	check(find_source(root, STAT, 47632) != null and find_source(root, STAT, 45660) != null, "the StatInfo_Base frame (Bg, StatBg) is drawn")
	check(find_source(root, STAT, 42656) != null and find_source(root, STAT, 16356) != null, "each stat's Img_Bg plate is drawn (STR .. DTH)")
	check(find_source(root, STAT, 2308) != null, "the original guide line is drawn")
	var extra: Dictionary = VIEW.extra_stat_values(hud)
	var dth: Node = find_source(root, STAT, 15392)
	var lfe: Node = find_source(root, STAT, 30376)
	check(dth != null and text_of(dth) == str(extra.get("DTH", "?")), "the DTH row shows the combination death stat: " + text_of(dth))
	check(lfe != null and text_of(lfe) == str(extra.get("LFE", "?")), "the LFE row shows the original skills' lfe: " + text_of(lfe))
	world.consumable_service.elixirs_used = 3
	controller._character_view.refresh()
	check(find_source(root, STAT, VIEW.STAT_ELIXIR_TITLE) != null and text_of(find_source(root, STAT, VIEW.STAT_ELIXIR_VALUE)) == "3", "the 엘릭서 line counts the elixirs drunk")
	check(find_source(root, STAT, 9404) == null, "the stat card starts closed")
	# Tap STR: its Btn_Pressed glow and the card with the STR lines.
	check(await tap_source(STAT, 44656), "STR's Btn_Normal is on screen")
	check(find_source(root, STAT, 9404) != null and find_source(root, STAT, 43036) != null, "tapping STR opens the Nd_Stat_Detail card and its pressed glow")
	check(text_of(find_source(root, STAT, 10288)) == "STR" and text_of(find_source(root, STAT, 9920)) == VIEW.stat_value(hud, "STR"), "the card's title and value are STR's")
	var labels: Array[String] = []
	line_texts(root, labels)
	var expected: Array[String] = []
	for line: Array in VIEW.stat_lines(hud, "STR"): expected.append(str(line[0]))
	check(labels == expected and not labels.is_empty(), "the card lists the sheet's STR lines: %s vs %s" % [labels, expected])
	check(_lines_inside_list(), "every card line's label and value sit inside the card's 180 x 150 ListView")
	# The card's own close button closes it.
	check(await tap_source(STAT, 13124), "the card's Btn_Close is on screen")
	check(find_source(root, STAT, 9404) == null and find_source(root, STAT, 43036) == null, "Btn_Close closes the card and the glow")
	# CHA (no breakdown) says so; tapping it again closes.
	check(await tap_source(STAT, 22020), "CHA's Btn_Normal is on screen")
	labels.clear()
	line_texts(root, labels)
	check(labels == ["세부 능력치 없음"], "CHA's card says it has no breakdown: " + str(labels))
	await tap_source(STAT, 20484)
	check(find_source(root, STAT, 9404) == null, "a second tap on the pressed stat closes the card")
	check(controller.character_is_open(), "the character window stays open")
	hud.call("_close_workspace")
	world.free()
	await frames(3)
