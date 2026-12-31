extends SceneTree
## The original bag item detail (UI/ToolTip/ToolTip_HudType_Right.csb):
## - an equipment limited to some classes names them in the first row (the
##   authored sample row is "클래스 / 요정/환술사"; ItemClassLimit rows),
##   continued in further value rows when they do not fit;
## - more rows than the 269-high list shows were cut off at 13: a drag on the
##   list now moves them, rows further down are built when they come near;
## - the registration face without its count has its label in the middle.
## Actual Main with the 523 pack at 2000x897, real touches.
## Without the pack nothing meaningful runs (skipped marker).
const MARK := "ITEM_DETAIL_ROWS_RESULT"
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")
const NamedTree = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const TOOLTIP = preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const CLASS_FILTER = preload("res://scripts/ui/original_ui/source_class_filter.gd")
## A box whose description is the longest of the 523 items, 장검, 커츠의 갑옷.
const LONG_ITEM: int = 268302
const SWORD: int = 702
const SET_ARMOR: int = 527
const LIST := "ListView_BasicInfo/Panel_set/Text_Desc"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_DETAIL_ROWS_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in range(n): await process_frame

func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame

func _drag(from: Vector2, by: float) -> void:
	await _touch(from, true)
	for step: int in 10:
		var event := InputEventScreenDrag.new()
		event.relative = Vector2(0.0, by / 10.0)
		event.position = from + event.relative * float(step + 1)
		root.push_input(event, true)
		await process_frame
	await _touch(from + Vector2(0.0, by), false)

func _run() -> void:
	var pack: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = true
	if pack: await _main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, pack and evidence.has("long"), "original bag detail rows on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Equipment with the most class names that are not every class.
func _many_classes() -> int:
	var SOURCE: Script = TOOLTIP.IDENTITY.SOURCE
	var counts: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ItemClassLimit"): counts[int(row.ItemClassID)] = int(counts.get(int(row.ItemClassID), 0)) + 1
	var ids: Array = counts.keys()
	ids.sort()
	for id: int in ids:
		if counts[id] == 12 and not TOOLTIP.IDENTITY.row(id).is_empty() and not SOURCE.related("ItemEquipSlot", "ItemClassID", id).is_empty(): return id
	return 0

func _main() -> void:
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"):
		world.queue_free()
		return
	await _frames(30)
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(ctl) or not ctl.has_method("item_tooltip") or not TOOLTIP.detail_supported(ctl.get("_pack")):
		evidence["main"] = "original UI pack not installed: skipped"
		world.queue_free()
		await _frames(3)
		return
	var many: int = _many_classes()
	var wanted: Array[int] = [LONG_ITEM, SWORD, SET_ARMOR, many]
	var grants: Array = []
	for id: int in wanted: grants.append({"item_class_id": id, "amount": 1, "bless_raw": 1, "enchant": 0})
	if not check(INV2.commit(world, grants, {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue the items %s" % str(wanted)):
		world.queue_free()
		return
	world._update_hud()
	await _frames(5)
	hud.toggle_inventory()
	await _frames(20)
	var bag: Variant = hud.lineage_inventory_ui
	var held: Dictionary = {}
	for entry: Dictionary in bag.source_inventory_entries_for_view():
		var reference: String = str(entry.reference)
		var physical: Variant = world.item_instances.get(reference.get_slice("@@@", 1)) if reference.contains("@@@") else null
		var id: int = int(physical.get("record", {}).get("source_item_class_id", 0)) if physical is Dictionary else 0
		if id == 0 and reference.contains("원본#%d" % LONG_ITEM): id = LONG_ITEM
		if id in wanted and not held.has(id): held[id] = reference
	check(held.size() == wanted.size(), "every item is in the bag: %s of %s" % [str(held), str(bag.source_inventory_entries_for_view().map(func(entry: Dictionary) -> String: return str(entry.reference)))])
	# Class names.
	for id: int in [SWORD, SET_ARMOR, many]:
		if not held.has(id): continue
		var started: int = Time.get_ticks_usec()
		check(bag.open_item_info(held[id]), "the bag detail opens for #%d" % id)
		evidence["open_ms %d" % id] = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)
		await _frames(5)
		var tip: RefCounted = ctl.item_tooltip()
		var classes: Array = CLASS_FILTER.classes_of(id)
		var rows: Array = tip.last_result.rows
		var texts: Array = _texts(tip, LIST)
		if classes.is_empty() or classes.size() == 13:
			check(str(rows[0][0]) != "클래스", "#%d has no class limit and no class row: %s" % [id, str(rows[0])])
		else:
			var names: String = ""
			for index: int in rows.size():
				if rows[index].size() < 3: break
				names += str(rows[index][1])
			var expected: Array = classes.map(func(value: int) -> String: return CLASS_FILTER.label(value))
			check(str(rows[0][0]) == "클래스" and names == "/".join(expected), "#%d names its classes first: %s" % [id, str(rows.slice(0, 7))])
			evidence["classes %d" % id] = rows.filter(func(row: Array) -> bool: return row.size() > 2).map(func(row: Array) -> String: return str(row[1]))
		check(texts.size() >= mini(rows.size(), 13) and texts[0] == str(rows[0][1]), "#%d draws its rows: %s" % [id, str(texts)])
		check(_overflow(tip).is_empty(), "#%d: no value leaves the list: %s" % [id, str(_overflow(tip))])
		_center(tip, id)
		_shot("detail_%d" % id)
		ctl.close_item_tooltip()
		await _frames(3)
	# A long description.
	if held.has(LONG_ITEM):
		var started: int = Time.get_ticks_usec()
		check(bag.open_item_info(held[LONG_ITEM]), "the bag detail opens for the long item")
		var opened: float = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)
		await _frames(5)
		var tip: RefCounted = ctl.item_tooltip()
		var rows: Array = tip.last_result.rows
		evidence["long"] = {"rows": rows.size(), "built": tip._row_parts.size(), "open_ms": opened}
		check(rows.size() > 40 and tip.last_result.get("scrolls", false), "all rows of the long description are kept: %d" % rows.size())
		check(tip._row_parts.size() < 20, "rows far below are not built yet: %d" % tip._row_parts.size())
		check(_in_list(tip, 0) and _in_list(tip, 12) and not _in_list(tip, 14), "the list starts at its first row")
		check(_overflow(tip).is_empty(), "no line leaves the list: %s" % str(_overflow(tip)))
		_shot("long_top")
		var clip: Control = tip._list_origin.get_parent()
		var middle: Vector2 = clip.get_global_transform_with_canvas() * (clip.size * Vector2(0.3, 0.6))
		var bag_view: Variant = ctl.get("_inventory_view")
		var bag_before: Array = _bag_places(bag_view)
		var top: float = _y(tip, 0)
		await _drag(middle, -100.0)
		check(ctl.item_tooltip_is_open() and is_equal_approx(_y(tip, 0), top - 100.0), "the rows follow the finger: %.1f -> %.1f" % [top, _y(tip, 0)])
		check(_bag_places(bag_view) == bag_before, "the bag's own list stays")
		for turn: int in 12: await _drag(middle, -150.0)
		check(tip._row_parts.size() == rows.size() and _in_list(tip, rows.size() - 1), "the drag reaches the last row: %d of %d" % [tip._row_parts.size(), rows.size()])
		var gap: float = _y(tip, rows.size() - 1) - _y(tip, rows.size() - 2)
		var scale: float = clip.get_global_transform_with_canvas().get_scale().y
		check(is_equal_approx(gap, 20.0 * scale), "the rows keep the original 20 px step: %.2f" % (gap / scale))
		check(_texts(tip, LIST) == rows.map(func(row: Array) -> String: return str(row[1])), "every row carries its own line")
		_shot("long_end")
		# The same item opened again (a refresh) keeps the place.
		var before: float = _y(tip, rows.size() - 1)
		var again: int = Time.get_ticks_usec()
		bag.open_item_info(held[LONG_ITEM])
		evidence.long["reopen_ms"] = snappedf((Time.get_ticks_usec() - again) / 1000.0, 0.1)
		await _frames(3)
		if ctl.item_tooltip_is_open(): check(is_equal_approx(_y(tip, rows.size() - 1), before), "the same item keeps its place")
		clip = tip._list_origin.get_parent()
		for turn: int in 12: await _drag(middle, 150.0)
		check(ctl.item_tooltip_is_open() and is_equal_approx(_y(tip, 0), top), "and back to the first row")
		# A press outside the list moves nothing.
		await _drag(middle + Vector2(0.0, -float(clip.size.y) * scale), -60.0)
		check(is_equal_approx(_y(tip, 0), top), "a drag from outside the list does not move it")
	ctl.close_item_tooltip()
	world.queue_free()
	await _frames(3)

func _bag_places(view: Variant) -> Array:
	var content: Variant = view.get("_scroll_content")
	return [(content as Node2D).position] if is_instance_valid(content) else []

func _center(tip: RefCounted, id: int) -> void:
	var face: Node2D = tip._row_node([tip._scene, tip._out], "ToolTip_Button/Registration_On/Button")
	var label: Node2D = tip._row_node([tip._scene, tip._out], "ToolTip_Button/Registration_On/Label")
	if face == null or label == null: return
	evidence["registration %d" % id] = [face.position.y, label.position.y]
	check(is_equal_approx(label.position.y, face.position.y - 1.0), "#%d: the registration label stands in the middle of its button" % id)

func _y(tip: RefCounted, index: int) -> float:
	return tip._row_label(tip._row_parts[index], LIST).get_global_transform_with_canvas().origin.y

func _in_list(tip: RefCounted, index: int) -> bool:
	if index >= tip._row_parts.size(): return false
	var clip: Control = tip._list_origin.get_parent()
	# A Panel_set's place is its lower edge.
	var panel: Node2D = tip._row_node(tip._row_parts[index], "ListView_BasicInfo/Panel_set")
	var y: float = (clip.get_global_transform_with_canvas().affine_inverse() * panel.get_global_transform_with_canvas().origin).y
	return y > 19.5 and y < clip.size.y + 0.5

## Lines whose text is wider than what the list leaves right of its place.
func _overflow(tip: RefCounted) -> Array:
	var out: Array = []
	var list: Node2D = tip._row_node(tip._row_parts[0], "ListView_BasicInfo")
	var clip: Control = list.find_child("SourceClipRect", true, false)
	for index: int in tip._row_parts.size():
		var label: Node2D = tip._row_label(tip._row_parts[index], LIST)
		var text: String = str(tip.last_result.rows[index][1])
		var x: float = (clip.get_global_transform_with_canvas().affine_inverse() * label.get_global_transform_with_canvas().origin).x
		var right: float = 64.0 + 144.0 if tip.last_result.rows[index].size() > 2 else clip.size.x
		if x + tip.METRICS.width(label.original_font, text, 14) > right + 0.5: out.append([index, text, x])
	return out

func _shot(name: String) -> void:
	var folder: String = OS.get_environment("TWILIGHT_TEST_SHOTS")
	if folder.is_empty() or DisplayServer.get_name() == "headless": return
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))

func _texts(tooltip: RefCounted, suffix: String) -> Array:
	var out: Array = []
	for part: Variant in tooltip._row_parts:
		var located: Dictionary = NamedTree.locate(part[0], part[1], suffix)
		if not located.get("ok", false): continue
		var owner: Node = located.player.source_nodes.get(located.offset)
		var label: Variant = owner.get_meta("source_text") if is_instance_valid(owner) and owner.has_meta("source_text") else null
		if label is Node and (label as Node).get("source_lines") != null: out.append("\n".join(label.source_lines))
	return out
