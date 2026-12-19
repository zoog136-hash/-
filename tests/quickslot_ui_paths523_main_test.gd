extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## User 2026-12-06 (523.1255) "여전히 큇슬롯에 안올라가는거 아주 많고".
## Every way a player puts a bag item on a quick slot, driven through the real
## controls (screen touches on the bag, its detail and the bottom slots) with
## a full bag built from the item definitions (every category):
##  detail: tap the item, open its detail (original magnifier / TWILIGHT
##          detail) and press 퀵슬롯 등록, then touch a bottom quick slot
##  drag:   hold the item and drag it onto a bottom quick slot
##  picker: touch an empty bottom quick slot (bag closed) -> 퀵슬롯 아이템
##          등록 search -> type the item's name -> touch its row
## A path passes when the slot holds that same held item with a positive
## count and (original quick bar) shows a picture: a blank slot reads as
## "not registered". Every refusal is recorded with its reason.
## Found (523.1255, original pack): the original item detail (magnifier and
## long-press popup) had no quick slot control at all; drag and the empty-slot
## search worked. The detail now has 퀵슬롯 for every held item and the search
## lists the held bag rows first.
## The original 523 pack (--source523-pack=...) audits the original bag over
## every bag row; the no-pack CI variant audits the TWILIGHT bag over an even
## spread of 10 rows (--limit=N, 0 = all). --per=N picks N definition rows per
## category for the bag (default 2), --all every row; --paths=drag,detail,
## picker, --only=name,..., --from=N, --size=WxH and --visible=N (bottom slot)
## narrow a run.
## Everything this test writes under user:// is put back at the end.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const Dummy = preload("res://scripts/quests/source_dummy523.gd")
## The runtime list (retired + the 2026-12-08 removals, removed_items523.gd):
## the game's own use and grant paths refuse exactly these, so a removed box
## (e.g. 멸마의 방어구 선택 상자(각인) #236363) is not offered as a usable row.
const Retired = preload("res://scripts/loot/retired_runtime_items523.gd")
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const BAG_IMAGES = preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const QUICK_ICON := 18488
const QUICK_BUTTON_PATH := "ToolTip_Button/Compare_On/Button"
var VISIBLE: int = 6
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var bag: Control
var native: bool = false
var audit: Dictionary = {}
var no_picture: Dictionary = {}
var tap_outcomes: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_UI_PATHS_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(3)

## A phone finger only reaches what is on the screen (the stretched
## viewport's visible rectangle); a headless push_input reaches anything.
func off_screen(point: Vector2) -> bool:
	return not point.is_finite() or not root.get_visible_rect().grow(-2.0).has_point(point)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5) if is_instance_valid(control) else Vector2.INF

## A finger held still past the hold time (wall clock: a smoothed frame
## delta can end a SceneTree timer before the gesture's own clock).
func hold(at: Vector2) -> void:
	touch(at, true)
	var pressed: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - pressed < int((L.TOUCH_HOLD_SECONDS + 0.1) * 1000.0):
		await process_frame
	await process_frame

func held_drag(from: Vector2, to: Vector2) -> void:
	await hold(from)
	for step: int in range(1, 7):
		var event := InputEventScreenDrag.new()
		event.index = 0; event.position = from.lerp(to, float(step) / 6.0); event.relative = (to - from) / 6.0
		root.push_input(event, true)
		await process_frame
	var transfer: Node = hud.pointer_transfer
	if "--debug" in args(): print("QUICKSLOT_UI_PATHS_DEBUG before release ", JSON.stringify({"mode":transfer.mode, "from":str(transfer.source.get("from", "")), "id":str(transfer.source.get("id", "")), "entry":transfer.source.get("entry", {}), "pointer":transfer.pointer}))
	touch(to, false)
	await frames(4)
	if "--debug" in args(): print("QUICKSLOT_UI_PATHS_DEBUG after release ", JSON.stringify({"mode":transfer.mode, "message":str(hud.message_label.text)}))

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func args() -> PackedStringArray: return OS.get_cmdline_user_args()

func group_of(row: Dictionary) -> String:
	var engraved: String = "각인:" if str(row.get("name", "")).contains("(각인)") else ""
	if row.get("source_m_native_item", false): return engraved + "N:" + str(FIELDS.field(row, "source_category_name", "?"))
	return engraved + "T:%s/%s" % [row.get("type", ""), row.get("slot", "")]

## A realistic full bag: rows of every category through the test-grant owner.
func fill_bag() -> void:
	var per: int = 2
	for arg: String in args():
		if arg.begins_with("--per="): per = maxi(1, int(arg.trim_prefix("--per=")))
	var every: bool = "--all" in args()
	# --match=a,b: every definition row whose name holds all the parts (e.g.
	# the engraved equipment boxes: --match=각인,상자).
	var match_parts: PackedStringArray = []
	for arg: String in args():
		if arg.begins_with("--match="): match_parts = arg.trim_prefix("--match=").split(",", false)
	# No original pack (CI): the original 523 records are the only catalogue
	# rows (#1559), so a no-pack run adds the test-only item fixture's rows
	# of every category (tests/support/original_item_fixture.gd; "[테스트]"
	# rows claim no original ID). Fixture same-name pairs stay out: the
	# "[테스트]" pair is same_name_variant()'s own case and the potion pair
	# shares an original record's name.
	if not native:
		ITEM_FIXTURE.install(w, ITEM_FIXTURE.RECORDS.keys().filter(func(kind: String) -> bool: return not kind.begins_with("shared_name") and kind != "potion_variant"))
	var picked: Dictionary = {}
	var refused: Array = []
	var name_stacks: int = 0
	for raw: Variant in w.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var row: Dictionary = raw
		if Retired.record(row) or Retired.retired_reference(str(row.get("name", ""))) or not Dummy.reason(row).is_empty(): continue
		var group: String = group_of(row)
		var name: String = str(row.get("name", ""))
		if not match_parts.is_empty():
			if Array(match_parts).any(func(part: String) -> bool: return not name.contains(part)): continue
		elif not every and int(picked.get(group, 0)) >= per: continue
		var before: int = int(w.inventory.get(name, 0))
		hud.message_label.text = ""
		var source_id: String = str(row.get("sourceId", ""))
		if not source_id.is_empty(): w._grant_playtest_catalog_variant(source_id, 2)
		else: w._grant_playtest_catalog_item(name, 2)
		if int(w.inventory.get(name, 0)) <= before and int(w.catalog_item_variant_count.get(name, 0)) > 1 and w._enhancement_kind_for_record(row).is_empty():
			# The test grant refuses a name several definitions share ("(각인)"
			# boxes/materials); drops and boxes still leave it as a name stack.
			w.inventory[name] = before + 2
			w.mark_ownership_changed()
			name_stacks += 1
		if int(w.inventory.get(name, 0)) <= before:
			refused.append("%s|%s|%s" % [group, name, str(hud.message_label.text)])
			continue
		picked[group] = int(picked.get(group, 0)) + 1
	w._update_hud(); hud.refresh_inventory(w.inventory)
	await frames(4)
	evidence["groups"] = picked.size()
	evidence["same_name_stacks"] = name_stacks
	var shared: Dictionary = {}
	for name: Variant in w.catalog_item_variant_count:
		if int(w.catalog_item_variant_count[name]) > 1: shared[name] = true
	evidence["catalogue_names_shared_by_variants"] = shared.size()
	evidence["grant_refused"] = refused.size()
	evidence["grant_refused_sample"] = refused.slice(0, 20)

func held(ref: String) -> bool:
	var name: String = ref.get_slice("@@@", 0)
	var id: String = ref.get_slice("@@@", 1) if ref.contains("@@@") else ""
	return int(w.inventory.get(name, 0)) > 0 and (id.is_empty() or str(w.item_instances.get(id, {}).get("name", "")) == name)

func quick_control() -> Control:
	return hud.original_quickslot_control(VISIBLE)

func slot_index() -> int: return hud.quickslot_index(VISIBLE)

func clear_slot() -> void:
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	w.ui_preferences.edited_quickslots[w.job_class] = true
	w._publish_player_quickslot_hud()
	await frames(2)

## "" when the slot holds this held item with a positive count and shows a
## picture, the reason otherwise.
func registered(ref: String, path: String) -> String:
	await frames(2)
	var entry: Variant = w.quickslots[slot_index()]
	if not entry is Dictionary or (entry as Dictionary).is_empty():
		var message: String = str(hud.message_label.text)
		return "%s: slot stays empty%s" % [path, (" (" + message + ")") if not message.is_empty() else ""]
	var resolved: String = w._quickslot_item_reference(entry)
	if resolved.is_empty() or w._quickslot_item_count(entry) <= 0: return path + ": slot shows count 0"
	if resolved.get_slice("@@@", 0) != ref.get_slice("@@@", 0) or not held(resolved): return path + ": slot resolves to another item " + resolved
	if native:
		var view: RefCounted = hud.original_main_ui_controller.get("_quickslot_view")
		if view == null or not view.is_open(): return path + ": original quick bar closed"
		var hit: Dictionary = view._hits.get(VISIBLE, {})
		var scene: Variant = hit.get("native_slot_scene")
		var icon: Variant = scene.get("source_nodes").get(QUICK_ICON) if is_instance_valid(scene) else null
		if not is_instance_valid(icon) or not (icon as Node2D).visible:
			# The bag's own original picture owner: when it has none either,
			# the bag slot is just as blank (count only); noted, not refused.
			var bag_picture: Dictionary = BAG_IMAGES.resolve_owned(hud, {"reference":ref, "name":ref.get_slice("@@@", 0)})
			if not bag_picture.get("ok", false):
				no_picture[ref.get_slice("@@@", 0)] = str(bag_picture.get("code", ""))
				return ""
			return path + ": registered but the quick slot shows no picture (the bag has one)"
	return ""

func record(ref: String, path: String, reason: String) -> void:
	var row: Dictionary = audit.get(ref, {})
	row[path] = reason
	audit[ref] = row

func close_windows() -> void:
	if hud.has_meta("patch523_reward_choice"):
		var choice: Variant = hud.get_meta("patch523_reward_choice")
		if is_instance_valid(choice): choice.queue_free()
		hud.remove_meta("patch523_reward_choice")
	var cash_select: Node = w.get_node_or_null("Source523CashSelect") if is_instance_valid(w) else null
	if is_instance_valid(cash_select):
		cash_select.name = "Source523CashSelectClosed"
		cash_select.queue_free()
	for popup: Node in root.find_children("*", "AcceptDialog", true, false):
		if (popup as Window).visible: (popup as Window).hide(); popup.queue_free()
	if bag.has_method("cancel_solvent_target"): bag.cancel_solvent_target()
	if native and hud.original_main_ui_controller.item_tooltip_is_open(): hud.original_main_ui_controller.close_item_tooltip()
	if native:
		# Windows an item use opens (enchant, store, refine, card windows, ...).
		var controller: Object = hud.original_main_ui_controller
		for closer: String in ["close_feature_windows", "close_enchant_window", "close_store_window", "close_refine_window", "close_production_window",
				"close_clan_window", "close_domination_window", "close_emblem_window", "close_teleport_window", "close_dungeon_window", "close_change_window",
				"close_shop_window", "close_storage_window", "close_skill_window", "close_dissolve_confirm", "close_enhance_action", "close_acquisition", "close_orim_skill_choice"]:
			if controller.has_method(closer): controller.call(closer)
		if controller.has_method("close_world_map"): controller.close_world_map()
	# An original window an item opened (its own close button runs this):
	# the HUD still names its section until then, and an empty quick slot
	# opens no search while a section is active.
	if (hud.workspace != null and hud.workspace.visible) or str(hud.active_section) not in ["", "inventory"]: hud._close_workspace()
	await frames(2)

func bag_open() -> bool:
	return hud.original_inventory_is_open() if native else bag.inventory_panel.is_visible_in_tree()

func open_bag() -> bool:
	# Since 2c01decc (#1888) the original bag stays open below a window opened
	# after it and closes only by its X: an open bag may lie under a window an
	# earlier item opened. Close it by its X and open it again on top.
	if bag_open() and not native: return true
	if bag_open(): await close_bag()
	await close_windows()
	hud.toggle_inventory()
	await frames(6)
	return bag_open()

func close_bag() -> void:
	if bag_open():
		if native: hud.original_main_ui_controller.close_inventory(); hud._close_workspace()
		else: hud.toggle_inventory()
	await close_windows()

## A screen point that the bag's own hit test gives to `ref`, scrolling the
## list (original rows) or its scroll container (TWILIGHT) to reach it.
## The original bag line that holds `ref` (0: the authored first line), or
## -1 when the view does not list it.
func bag_line(view: RefCounted, ref: String) -> int:
	if (view._authored_assignments as Dictionary).values().has(ref): return 0
	var lines: Array = view._lines
	for index: int in lines.size():
		if (lines[index] as Dictionary).values().has(ref): return index + 1
	return -1

func reveal(ref: String) -> Vector2:
	if native:
		var view: RefCounted = hud.original_main_ui_controller._inventory_view
		var at_top: bool = false
		# Jump straight to the row (two lines below the top, clear of the
		# view's edges, where the stepping loop used to leave it), then step.
		# Stepping from the top every time made the reopen-per-item paths
		# (detail, picker) quadratic: 746 rows did not finish in 2700 s.
		var line: int = bag_line(view, ref)
		var content: Variant = view.get("_scroll_content")
		if line > 2 and content is Node2D and is_instance_valid(content):
			var target: float = float(view._scroll_top) - view.ROW_PITCH * float(line - 2)
			var scale_y: float = absf((content as Node2D).get_global_transform_with_canvas().get_scale().y)
			hud.original_inventory_scroll_by((target - (content as Node2D).position.y) * scale_y)
			await process_frame
		for attempt: int in 400:
			if view._hits.has(ref):
				var point: Vector2 = center(view._hits[ref].control)
				if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
			var moved: Dictionary = hud.original_inventory_scroll_by(-120.0)
			if not moved.get("ok", false): return Vector2.INF
			if is_equal_approx(float(moved.position), float(moved.bottom)):
				# The last row only shows at the very bottom: look there first.
				await process_frame
				if view._hits.has(ref):
					var last: Vector2 = center(view._hits[ref].control)
					if str(hud.original_inventory_hit_at(last).get("reference", "")) == ref: return last
				if at_top: return Vector2.INF
				at_top = true
				hud.original_inventory_scroll_by(100000.0)
			await process_frame
		return Vector2.INF
	var scroll: ScrollContainer = bag.grid_scroll
	for attempt: int in 2:
		for step: int in 400:
			var button: Control = bag.slot_buttons.get(ref)
			if is_instance_valid(button) and button.is_visible_in_tree():
				var point: Vector2 = center(button)
				if scroll.get_global_rect().grow(-6).has_point(point) and hud.pointer_transfer.inside(button, point): return point
			var before: int = scroll.scroll_vertical
			scroll.scroll_vertical += int(scroll.size.y * 0.5)
			await frames(2)
			if scroll.scroll_vertical == before: break
		scroll.scroll_vertical = 0
		await frames(2)
	return Vector2.INF

func bag_refs() -> Array:
	var refs: Array = []
	var shown: Array = []
	for entry: Dictionary in bag._inventory_entries(): shown.append(str(entry.get("reference", "")))
	# The bag's own display order (the list is swept top to bottom).
	if native and await open_bag():
		var listed: Dictionary = {}
		for ref: String in shown: listed[ref] = true
		var order: Array = []
		for ref: String in bag.sorted_references:
			if listed.has(ref) and listed[ref]: order.append(ref); listed[ref] = false
		for ref: String in shown:
			if listed[ref]: order.append(ref)
		shown = order
	for ref: String in shown:
		if ref.is_empty() or not held(ref): continue
		if ref.contains("@@@") and w._is_instance_equipped(ref.get_slice("@@@", 1)): continue
		refs.append(ref)
	return refs

## The CI variant (no pack) audits an even spread of the bag; the pack audit
## takes every bag row unless --limit=N.
func limited(refs: Array) -> Array:
	var limit: int = 0 if native or "--all" in args() else 10
	for arg: String in args():
		if arg.begins_with("--limit="): limit = int(arg.trim_prefix("--limit="))
	for arg: String in args():
		if arg.begins_with("--only="):
			var parts: PackedStringArray = arg.trim_prefix("--only=").split(",")
			return refs.filter(func(ref: String) -> bool: return Array(parts).any(func(part: String) -> bool: return ref.get_slice("@@@", 0).contains(part)))
	if limit <= 0 or refs.size() <= limit: return refs
	var picked: Array = []
	for i: int in limit: picked.append(refs[int(float(i) * refs.size() / limit)])
	return picked

func popup_button(suffix: String) -> Control:
	var tip: RefCounted = hud.original_main_ui_controller.item_tooltip()
	if tip == null or not hud.original_main_ui_controller.item_tooltip_is_open(): return null
	var located: Dictionary = TREE.locate(tip._scene, tip._out, suffix)
	if not located.get("ok", false): return null
	var node: Variant = located.player.source_nodes.get(located.offset)
	var button: Variant = node.get_meta("source_button", null) if is_instance_valid(node) else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	return area if area is Control and (area as Control).is_visible_in_tree() else null

## Path 1: the item's detail -> 퀵슬롯 등록 -> a bottom quick slot.
func via_detail(ref: String) -> String:
	await clear_slot()
	# A detail left open by a refused item would cover the next bag slot.
	if native and hud.original_main_ui_controller.item_tooltip_is_open(): hud.original_main_ui_controller.close_item_tooltip()
	if native:
		# Windows an item use opens (enchant, store, refine, card windows, ...).
		var controller: Object = hud.original_main_ui_controller
		for closer: String in ["close_feature_windows", "close_enchant_window", "close_store_window", "close_refine_window", "close_production_window",
				"close_clan_window", "close_domination_window", "close_emblem_window", "close_teleport_window", "close_dungeon_window", "close_change_window",
				"close_shop_window", "close_storage_window", "close_skill_window", "close_dissolve_confirm", "close_enhance_action", "close_acquisition", "close_orim_skill_choice"]:
			if controller.has_method(closer): controller.call(closer)
		if controller.has_method("close_world_map"): controller.close_world_map()
	if not native and bag.detail_active: bag.close_detail()
	if not await open_bag(): return "detail: bag does not open"
	var at: Vector2 = await reveal(ref)
	if not at.is_finite(): return "detail: bag slot not reachable"
	await tap(at)
	if bag.selected_item != ref: return "detail: tap does not select it"
	var register: Control
	if native:
		var view: RefCounted = hud.original_main_ui_controller._inventory_view
		if not is_instance_valid(view._detail_area): return "detail: no magnifier on the selected slot"
		if off_screen(center(view._detail_area)): return "detail: magnifier off screen at %s" % str(center(view._detail_area))
		await tap(center(view._detail_area))
		if not hud.original_main_ui_controller.item_tooltip_is_open(): return "detail: magnifier does not open the detail"
		register = popup_button(QUICK_BUTTON_PATH)
		if register == null: return "detail: no 퀵슬롯 등록 button in the original item detail"
	else:
		# The TWILIGHT bag's detail: a long press released in place.
		await hold(at)
		touch(at, false)
		await frames(3)
		if not bag.detail_active: return "detail: long press opens no detail"
		register = bag.quick_button
		if not register.is_visible_in_tree(): return "detail: Q등록 hidden"
		if register.disabled: return "detail: Q등록 disabled (%s)" % register.tooltip_text
	if off_screen(center(register)): return "detail: 퀵슬롯 button off screen at %s (screen %s)" % [str(center(register)), str(root.get_visible_rect().size)]
	await tap(center(register))
	if hud.pending_quickslot_binding.is_empty(): return "detail: 퀵슬롯 등록 opens no slot choice (%s)" % str(hud.message_label.text)
	var quick: Control = quick_control()
	if not is_instance_valid(quick) or not quick.is_visible_in_tree(): return "detail: bottom quick slot hidden behind the window"
	if off_screen(center(quick)): return "detail: bottom quick slot off screen"
	await tap(center(quick))
	var reason: String = await registered(ref, "detail")
	await close_windows()
	return reason

## Path 2: hold the bag item and drop it on a bottom quick slot.
func via_drag(ref: String) -> String:
	await clear_slot()
	if not await open_bag(): return "drag: bag does not open"
	var at: Vector2 = await reveal(ref)
	if not at.is_finite(): return "drag: bag slot not reachable"
	var quick: Control = quick_control()
	if not is_instance_valid(quick) or not quick.is_visible_in_tree(): return "drag: bottom quick slot hidden while the bag is open"
	var drop: Vector2 = center(quick)
	if off_screen(at) or off_screen(drop): return "drag: bag slot or quick slot off screen"
	var start_hit: String = str(hud.original_inventory_hit_at(at).get("reference", "")) if native else ref
	await held_drag(at, drop)
	var reason: String = await registered(ref, "drag")
	if not reason.is_empty() and native:
		reason += " [start=%s at=%s drop_blocked=%s drop_on_bag=%s]" % [start_hit == ref, str(at), str(hud.original_source_pointer_capture_blocked(drop)), str(not hud.original_inventory_hit_at(drop).is_empty())]
	if not bag_open(): await close_windows()
	return reason

## Path 3: an empty bottom slot with the bag closed opens the search.
func via_picker(ref: String, catalogue_row: bool = false) -> String:
	await close_bag()
	await clear_slot()
	var quick: Control = quick_control()
	if not is_instance_valid(quick): return "picker: no bottom quick slot"
	await tap(center(quick))
	var picker: Node = hud.workspace.find_child("QuickslotItemSearch", true, false) if hud.workspace != null and hud.workspace.visible else null
	if picker == null: return "picker: touching the empty slot opens no search (%s)" % str(hud.message_label.text)
	var record: Dictionary = bag._find_item_record(ref)
	var label: String = IDENTITY.plain_text(str(record.get("source_display_name", ref.get_slice("@@@", 0))))
	var query: LineEdit = picker.find_child("QuickslotSearchQuery", true, false)
	query.text = label
	await tap(center(picker.find_child("QuickslotSearchSubmit", true, false)))
	var key: String = w._quickslot_catalog_key(record)
	for page: int in 60:
		for i: int in 4:
			var row: Button = picker.find_child("QuickslotSearchResult%d" % i, true, false)
			if row == null or not row.visible: continue
			var target: String = str(row.get_meta("bag_reference", ""))
			var catalogue_match: bool = not key.is_empty() and str(row.get_meta("catalog_key", "")) == key and target.is_empty()
			if not catalogue_match and (catalogue_row or target != ref): continue
			await tap(center(row))
			var reason: String = await registered(ref, "picker")
			await close_windows()
			return reason
		var next: Button = picker.find_child("QuickslotSearchNext", true, false)
		if next == null or not next.visible: break
		await tap(center(next))
		await process_frame
	var why: String = "no row for the held item" if not key.is_empty() else "catalogue key withheld (same-name variants)"
	await close_windows()
	return "picker: %s (\"%s\", %s)" % [why, label, str(picker.get("_summary").text) if is_instance_valid(picker) else ""]

## A name shared by several catalogue variants (e.g. "(각인)" materials):
## the search's catalogue row names one variant (or none), which a held
## name-only stack never matches (the slot showed 0). A held stack of it (as a
## drop leaves it) must be found as held and registered from its detail too.
func same_name_variant() -> void:
	var name: String = ""
	# Original 523 only (#1513, 2026-12-09): original non-equipment records
	# never share a name (native keys carry " · 원본#<id>"); the Inven variant
	# rows this used (e.g. 다크엘프 장군의 배지) are gone. The case uses the
	# fixture's "[테스트]" same-name pair in both modes: the potion pair's name
	# is also a real original record with the pack, which made the name a
	# fixture-only collision (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(w, ["shared_name", "shared_name_variant"])
	for raw: Variant in w.catalog_db.get("아이템", []):
		if not raw is Dictionary or not ITEM_FIXTURE.is_fixture(raw): continue
		var row: Dictionary = raw
		if int(w.catalog_item_variant_count.get(row.get("name"), 0)) <= 1 or not w._enhancement_kind_for_record(row).is_empty(): continue
		if Retired.record(row) or Retired.retired_reference(str(row.get("name", ""))) or not Dummy.reason(row).is_empty(): continue
		# A legacy twin name (legacy_twin_ids, user 2026-12-08 "쌍둥이 552종은
		# 삭제해") is not a held variant in play: a bare balance of it is folded
		# into its 523 item on load (legacy_item_migration523) and the search
		# offers that 523 item, not the twin row.
		var twins: Variant = w.get("legacy_twin_ids")
		if twins is Dictionary and (twins as Dictionary).has(str(row.get("name", ""))): continue
		name = str(row.name)
		break
	if not check(not name.is_empty(), "the catalogue has a same-name variant item"): return
	w.inventory[name] = int(w.inventory.get(name, 0)) + 2
	w.mark_ownership_changed()
	w._update_hud(); hud.refresh_inventory(w.inventory)
	await frames(3)
	evidence["same_name_variant"] = [name, w._quickslot_catalog_key(w._find_catalog_item_record(name))]
	for path: String in ["picker", "detail", "catalogue row"]:
		var reason: String
		match path:
			"picker": reason = await via_picker(name)
			"detail": reason = await via_detail(name)
			# Its catalogue row (an older slot, or chosen instead of the held
			# row): the variant the bag reads the stack as uses that stack.
			"catalogue row": reason = await via_picker(name, true)
		check(reason.is_empty(), "held same-name variant %s registers through the %s: %s" % [name, path, reason])
	await close_bag()

## The same item used from the open bag (tap, then tap again while its
## 사용/장착 marker shows): the message the bag answers.
func bag_use(ref: String) -> String:
	if not await open_bag(): return "bag does not open"
	var at: Vector2 = await reveal(ref)
	if not at.is_finite(): return "bag slot not reachable"
	hud.message_label.text = ""
	await tap(at)
	await frames(2)
	await tap(at)
	await frames(6)
	var answer: String = str(hud.message_label.text)
	await close_windows()
	await close_bag()
	return answer

## An original feature window (e.g. 문양, which a 문양 초기화 두루마리 opens).
func feature_window_open() -> bool:
	var controller: Variant = hud.get("original_main_ui_controller")
	return is_instance_valid(controller) and controller.has_method("feature_window_is_open") and controller.feature_window_is_open()

## A choice dialog (e.g. 엘릭서 / 속성 강화 주문서: pick the stat or target,
## nothing is spent before 확인).
func popup_open() -> bool:
	return root.find_children("*", "AcceptDialog", true, false).any(func(n: Node) -> bool: return (n as Window).visible and not n.is_queued_for_deletion())

## Path 4 (--paths=...tap): the registered slot touched with the bag closed
## does what the bag's own use does. Registration goes through the same
## request the bag controls send. Passes when the touch did something
## (stack spent, a window/selection/confirmation opened, equipment toggled,
## a buff started) or when the bag itself has no use for the item (materials:
## its own 사용/장착 marker is absent); the outcome kinds are counted.
func via_tap_use(ref: String) -> String:
	await close_bag()
	await clear_slot()
	var action: String = str(bag.item_action_kind(ref))
	hud.quickslot_assignment_requested.emit(slot_index(), "item", ref)
	await frames(2)
	var entry: Variant = w.quickslots[slot_index()]
	if not entry is Dictionary or (entry as Dictionary).is_empty(): return "tap: registration request refused (%s)" % str(hud.message_label.text)
	var name: String = ref.get_slice("@@@", 0)
	# A teleport (map loading) use is the bag's own loading route; it is not
	# run here (the audit world does not process, so the move never ends).
	if w._item_requests_map_loading(ref):
		tap_outcomes[ref] = ["map move", "", action]
		return ""
	var before: int = int(w.inventory.get(name, 0))
	var worn: String = JSON.stringify(w.equipped_items) + str(w.equipped_ammo)
	var buffs: int = w.active_item_buffs.size()
	if hud._source_modal_owns_pointer() or feature_window_open() or popup_open() or hud.reward_choice_blocks_pointer() or is_instance_valid(w.get_node_or_null("Source523CashSelect")): return "tap: a window from an earlier use is still open"
	hud.message_label.text = ""
	var quick: Control = quick_control()
	if not is_instance_valid(quick) or off_screen(center(quick)): return "tap: quick slot not on screen"
	await tap(center(quick))
	await frames(6)
	var outcome: String = ""
	if int(w.inventory.get(name, 0)) < before: outcome = "spent"
	elif JSON.stringify(w.equipped_items) + str(w.equipped_ammo) != worn: outcome = "equipment"
	elif w.active_item_buffs.size() != buffs: outcome = "buff"
	elif hud.reward_choice_blocks_pointer(): outcome = "selection"
	elif hud._source_modal_owns_pointer(): outcome = "original window"
	elif feature_window_open(): outcome = "original window " + str(hud.active_section)
	elif popup_open(): outcome = "choice dialog"
	elif bag_open(): outcome = "bag target selection"
	elif hud.get_node("Root").get_children().any(func(n: Node) -> bool: return n.name == "TwilightConfirmation" and not n.is_queued_for_deletion()): outcome = "confirmation"
	elif hud.workspace != null and hud.workspace.visible: outcome = "window"
	elif is_instance_valid(w.get_node_or_null("Source523CashSelect")): outcome = "selection"
	var message: String = str(hud.message_label.text)
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation": dialog.queue_free()
	await close_windows()
	if outcome.is_empty(): outcome = "no direct use" if action.is_empty() else ""
	if outcome.is_empty():
		# The item's own rule (class, level, already learned, ...): the bag
		# answers the same for the same item.
		var answer: String = await bag_use(ref)
		if not message.is_empty() and answer == message: outcome = "item rule (the bag answers the same)"
		else:
			tap_outcomes[ref] = ["", message, action]
			return "tap: the bag shows %s but the slot touch did nothing (%s; the bag: %s)" % [action, message, answer]
	tap_outcomes[ref] = [outcome, message, action]
	return ""

## One path at a time over the whole bag (in its shown order), so the bag
## is not rebuilt between items of the drag sweep.
func run_paths(refs: Array) -> void:
	var only: String = ""
	for arg: String in args():
		if arg.begins_with("--paths="): only = arg.trim_prefix("--paths=")
	for ref: String in refs: record(ref, "group", group_of(bag._find_item_record(ref)))
	var from: int = 0
	for arg: String in args():
		if arg.begins_with("--from="): from = int(arg.trim_prefix("--from="))
	refs = refs.slice(from)
	for path: String in ["drag", "detail", "picker", "tap"]:
		if not only.is_empty() and not only.contains(path): continue
		if path == "tap" and not only.contains("tap"): continue
		var done: int = 0
		var started: int = Time.get_ticks_msec()
		if path == "picker": await close_bag()
		for ref: String in refs:
			if not held(ref): continue
			w.item_use_cooldowns = {}
			var reason: String
			match path:
				"drag": reason = await via_drag(ref)
				"detail": reason = await via_detail(ref)
				"picker": reason = await via_picker(ref)
				"tap": reason = await via_tap_use(ref)
			record(ref, path, reason)
			if not reason.is_empty(): print("QUICKSLOT_UI_PATHS_REFUSED ", JSON.stringify([path, audit[ref].get("group", ""), ref.get_slice("@@@", 0), reason]))
			done += 1
			if done % 50 == 0: print("QUICKSLOT_UI_PATHS_PROGRESS %s %d/%d %ds" % [path, done, refs.size(), (Time.get_ticks_msec() - started) / 1000])
		evidence[path + "_seconds"] = (Time.get_ticks_msec() - started) / 1000

func summarize() -> void:
	var counts: Dictionary = {}
	var reasons: Dictionary = {}
	var categories: Dictionary = {}
	var by_group: Dictionary = {}
	for ref: String in audit:
		var row: Dictionary = audit[ref]
		for path: String in ["drag", "detail", "picker", "tap"]:
			if not row.has(path): continue
			var reason: String = str(row[path])
			var key: String = path + (":ok" if reason.is_empty() else ":refused")
			counts[key] = int(counts.get(key, 0)) + 1
			var group: String = str(row.get("group", "")).get_slice("/", 0)
			if not by_group.has(group): by_group[group] = {}
			by_group[group][key] = int(by_group[group].get(key, 0)) + 1
			if reason.is_empty(): continue
			var kind: String = reason.get_slice(" (", 0).get_slice(" [", 0)
			if not reasons.has(kind): reasons[kind] = []
			reasons[kind].append("%s|%s" % [row.get("group", ""), ref.get_slice("@@@", 0)])
			categories[str(row.get("group", ""))] = true
	evidence["audited"] = audit.size()
	evidence["counts"] = counts
	evidence["counts_by_category"] = by_group
	var outcomes: Dictionary = {}
	for ref: String in tap_outcomes: outcomes[str(tap_outcomes[ref][0])] = int(outcomes.get(str(tap_outcomes[ref][0]), 0)) + 1
	if not outcomes.is_empty(): evidence["tap_outcomes"] = outcomes
	evidence["refused_categories"] = categories.keys()
	evidence["no_original_picture_in_bag_either"] = no_picture
	var shown: Dictionary = {}
	for kind: String in reasons: shown[kind] = {"count":reasons[kind].size(), "sample":reasons[kind].slice(0, 8)}
	print("QUICKSLOT_UI_PATHS_SUMMARY ", JSON.stringify({"native":native, "audited":audit.size(), "counts":counts, "reasons":shown}))
	for kind: String in reasons:
		check(false, "%s: %d items (%s)" % [kind, reasons[kind].size(), reasons[kind][0]])

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	for arg: String in args():
		if arg.begins_with("--size="): root.size = Vector2i(int(arg.trim_prefix("--size=").get_slice("x", 0)), int(arg.trim_prefix("--size=").get_slice("x", 1)))
		if arg.begins_with("--visible="): VISIBLE = int(arg.trim_prefix("--visible="))
	evidence["screen"] = [root.size.x, root.size.y, VISIBLE]
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if check(QA.enter_game(w, "기사"), "actual Main map entry"):
		hud = w.hud; bag = hud.lineage_inventory_ui
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		w.level = 85
		# Room for a full bag and what its boxes hold (a bag over the weight
		# limit refuses every use: 무거워서 사용할 수 없습니다).
		w.con_stat = 100000
		await frames(20)
		native = hud.has_method("requires_original_inventory_ui") and hud.requires_original_inventory_ui() and is_instance_valid(hud.get("original_main_ui_controller"))
		if not native:
			# Without the pack the catalog holds only the pinned non-original
			# records, which are being removed (2026-12-10); the bag of many
			# categories comes from the test-only fixture records instead.
			ITEM_FIXTURE.install(w, ["potion", "mana_potion", "sword", "bow", "helmet", "armor", "ring", "necklace", "belt", "earring", "box", "seal"])
		await fill_bag()
		var refs: Array = await bag_refs()
		evidence["bag_rows"] = refs.size()
		print("QUICKSLOT_UI_PATHS_BAG ", JSON.stringify({"native":native, "rows":refs.size(), "entries":bag._inventory_entries().size()}))
		var full: bool = check(refs.size() >= (1 if Array(args()).any(func(arg: String) -> bool: return arg.begins_with("--match=")) else 20), "a full bag of many categories (%d rows)" % refs.size())
		refs = limited(refs)
		evidence["audited_rows"] = refs.size()
		if full:
			if native: check(await open_bag(), "the original bag opens")
			await run_paths(refs)
			summarize()
			await same_name_variant()
		await close_bag()
		await clear_slot()
	if is_instance_valid(w): w.queue_free()
	await frames(4)
	restore_user("user://")
	print("QUICKSLOT_UI_PATHS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, native, "original bag/detail/picker paths over every bag row")))
	quit(0 if failures.is_empty() else 1)
