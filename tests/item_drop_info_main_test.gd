extends SceneTree
## 획득처 of the bag's item detail opens the original "아이템 획득처" panel
## (UI/FloatingUi/ItemDropInfo_All.csb) beside it, as ToolTipScene places the
## two: monster drops and the other sources together, a drag to the last row,
## the original line when there is no source. An item that is only crafted
## keeps the recipe list.
## Actual Main with the 523 pack at 2000x897, real touches.
## Without the pack nothing meaningful runs (skipped marker).
const MARK := "ITEM_DROP_INFO_RESULT"
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")
const NamedTree = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const TOOLTIP = preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const ACQ = preload("res://scripts/acquisition523/item_acquisition523.gd")
const BACK = preload("res://scripts/ui/back_key.gd")
## 아데나 is no bag item: 가죽 (drops, shop or dungeon, recipes), 무기 마법
## 주문서 (drops and other sources), 용해제 (각인) (none), 마법사 모자 (각인)
## (only recipes).
const MIXED: int = 366
const SCROLL_ITEM: int = 137
const NONE: int = 183
const CRAFTED: int = 257
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_DROP_INFO_FAIL: ", label)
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
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, pack and evidence.has("panel"), "original acquisition panel on actual Main")))
	quit(0 if failures.is_empty() else 1)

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
	var wanted: Array[int] = [MIXED, SCROLL_ITEM, NONE, CRAFTED]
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
		if id == 0: id = int(bag._item_class_id(bag._source_info_record(bag._item_visual_record(reference, bag._find_item_record(reference)))))
		if id in wanted and not held.has(id): held[id] = reference
	check(held.size() == wanted.size(), "every item is in the bag: %s of %s" % [str(held), str(bag.source_inventory_entries_for_view().map(func(entry: Dictionary) -> String: return str(entry.reference)))])
	for id: int in [SCROLL_ITEM, MIXED]:
		if not held.has(id): continue
		var tip: RefCounted = await _detail(bag, ctl, held[id])
		var data: Dictionary = ACQ.sources(id, hud.has_method("open_trial_dungeon"))
		var started: int = Time.get_ticks_usec()
		await _press(tip._scene, tip._out, "ToolTip_Button/ItemDrop_On/Button")
		var spent: float = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)
		if not check(tip.is_open() and tip.drop_info_is_open() and not ctl.acquisition_is_open(), "#%d: 획득처 opens the original panel beside the detail: %s" % [id, str(tip.drop_info.last_result if tip.drop_info != null else {})]): continue
		var panel: RefCounted = tip.drop_info
		evidence["panel" if id == SCROLL_ITEM else "panel mixed"] = {"rows": panel.rows.size(), "built": panel.built, "press_ms": spent, "first": panel.rows[0]}
		var texts: Dictionary = {}
		for source: Dictionary in data.acquirements: texts[str(source.text)] = true
		var repeated: Dictionary = {}
		for row: Dictionary in panel.rows: repeated[str([row.area, row.detail])] = true
		check(repeated.size() == panel.rows.size() and panel.rows.all(func(row: Dictionary) -> bool: return not row.area.is_empty() and row.area != "-"), "#%d: every row names something, none twice" % id)
		check(panel.rows.size() == data.drops.size() + texts.size() and data.drops.size() > 0 and texts.size() > 0, "#%d: drops and the other sources together: %d + %d" % [id, data.drops.size(), data.acquirements.size()])
		check(panel.built < 10 and panel.last_result.get("rows_problem", "") == "", "#%d: rows out of view are not built yet: %d %s" % [id, panel.built, str(panel.last_result)])
		var own: Rect2 = TOOLTIP.OutsideCloser.node_rect(panel._panel)
		var beside: Rect2 = tip._closer.panel_rect()
		check(own.end.x < beside.position.x + 20.0 and own.position.x > 0.0, "#%d: the panel stands left of the detail: %s %s" % [id, str(own), str(beside)])
		await _shot("panel_%d" % id)
		var middle: Vector2 = panel._clip.get_global_transform_with_canvas() * (panel._clip.size * Vector2(0.4, 0.5))
		var top: float = panel._content.position.y
		var travel: float = maxf(0.0, 61.0 * panel.rows.size() - 5.0 - panel._size.y)
		for turn: int in ceili(travel / 100.0) + 1: await _drag(middle, -150.0)
		check(tip.is_open() and panel.is_open(), "#%d: a drag on the panel closes nothing" % id)
		check(panel.built == panel.rows.size() and is_equal_approx(top - panel._content.position.y, travel), "#%d: the drag ends at the last row: %d of %d, %.1f of %.1f" % [id, panel.built, panel.rows.size(), top - panel._content.position.y, travel])
		await _shot("panel_end_%d" % id)
		check(world.hud.workspace == null or not world.hud.workspace.visible, "nothing below was opened")
		if id == SCROLL_ITEM:
			check(BACK._popup(ctl) and tip.is_open() and not panel.is_open(), "the back key closes the panel first")
			await _press(tip._scene, tip._out, "ToolTip_Button/ItemDrop_On/Button")
			check(panel.is_open(), "획득처 opens it again")
			await _press(tip._scene, tip._out, "ToolTip_Button/ItemDrop_On/Button")
			check(tip.is_open() and not panel.is_open(), "and a second press closes it")
		else:
			await _touch(Vector2(200.0, 450.0), true)
			await _touch(Vector2(200.0, 450.0), false)
			await _frames(3)
			check(not ctl.item_tooltip_is_open() and not panel.is_open(), "a touch outside both closes both")
		ctl.close_item_tooltip()
		await _frames(3)
	if held.has(NONE):
		var tip: RefCounted = await _detail(bag, ctl, held[NONE])
		await _press(tip._scene, tip._out, "ToolTip_Button/ItemDrop_On/Button")
		var empty: Node2D = null
		if check(tip.drop_info_is_open() and tip.drop_info.rows.is_empty(), "an item without a source opens the panel"):
			for node: Node in tip.drop_info._scene.find_children("*", "", true, false):
				if node.has_meta("source_text") and str(node.get_meta("source_text").original_options.text) == "획득처 정보가 없습니다.": empty = node
			check(empty != null and empty.is_visible_in_tree(), "with the original line 획득처 정보가 없습니다.")
			await _shot("panel_none")
		ctl.close_item_tooltip()
		await _frames(3)
	if held.has(CRAFTED):
		var tip: RefCounted = await _detail(bag, ctl, held[CRAFTED])
		await _press(tip._scene, tip._out, "ToolTip_Button/ItemDrop_On/Button")
		var popup: RefCounted = ctl._acquisition_popup
		check(ctl.acquisition_is_open() and popup.last_result.get("mode") == "craft" and not tip.is_open(), "an item that is only crafted keeps the recipe list: %s" % (str(popup.last_result) if popup != null else "none"))
		ctl.close_acquisition()
	ctl.close_item_tooltip()
	world.queue_free()
	await _frames(3)

func _detail(bag: Variant, ctl: Variant, reference: String) -> RefCounted:
	check(bag.open_item_info(reference), "the bag detail opens: %s" % reference)
	await _frames(5)
	return ctl.item_tooltip()

func _press(scene: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary = NamedTree.locate(scene, out, suffix)
	if not check(located.get("ok", false), "the button is there: %s" % suffix): return
	var area: Control = located.player.source_nodes[located.offset].get_meta("source_button").get("_input_area")
	var point: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	await _touch(point, true)
	await _touch(point, false)
	await _frames(3)

func _shot(name: String) -> void:
	var folder: String = OS.get_environment("TWILIGHT_TEST_SHOTS")
	if folder.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
