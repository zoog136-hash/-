extends SceneTree
## Original bag 일괄 용해 (user 2026-12-07 "세부 UI까지 전부 적용해"):
## Inventory_All Btn_Delete_Multi enters the multi-select mode, slot taps
## show Common_Slot Sp_Check on dissolvable equipment, Nd_Sub Btn_Dissolve
## opens the original 용해 confirmation for every checked item and its 확인
## dissolves exactly those, Btn_Cancel leaves the mode.
##   godot --headless --path <repo> --script res://tests/inventory_multi_dissolve_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real taps
## Writes a save: runs isolated with a private HOME.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const CHROME = preload("res://scripts/ui/original_ui/source_main_inventory_bindings.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const DISSOLVE = preload("res://scripts/refine523/bless_refine523_service.gd")
const MEMBER := "UI/FloatingUi/Inventory_All.csb"
const WEAPON: int = 248
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("INVENTORY_MULTI_DISSOLVE_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_model()
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real(base)
	print("INVENTORY_MULTI_DISSOLVE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "multi dissolve in the original bag on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _model() -> void:
	var chrome := CHROME.new()
	chrome._multi_supported = true
	var idle: Dictionary = chrome._mode_visibility("")
	check(idle[CHROME.DELETE_MULTI] and not idle[CHROME.DELETE_BUTTON] and not idle[CHROME.MULTI_CANCEL] and not idle[CHROME.DISSOLVE_BUTTON], "nothing selected shows Btn_Delete_Multi in the Btn_Delete place")
	var picked: Dictionary = chrome._mode_visibility("a@@@1")
	check(picked[CHROME.DELETE_BUTTON] and not picked[CHROME.DELETE_MULTI], "a selected item shows the single Btn_Delete")
	chrome._multi = true
	var multi: Dictionary = chrome._mode_visibility("")
	check(multi[CHROME.MULTI_CANCEL] and multi[CHROME.DISSOLVE_BUTTON] and not multi[CHROME.DELETE_MULTI] and not multi[CHROME.LOCK_BUTTON] and not multi[CHROME.SORT_BUTTON] and not multi[CHROME.MOVE_BUTTON] and not multi.has(CHROME.EXTENSION_BUTTON), "multi-select shows only Nd_Sub 취소/용해")
	check(multi[CHROME.DISSOLVE_DISABLED] and not multi[CHROME.DISSOLVE_NORMAL], "용해 is disabled until something is checked")
	chrome._checked.append("a@@@1")
	check(chrome._mode_visibility("")[CHROME.DISSOLVE_NORMAL] and chrome.is_checked("a@@@1"), "a checked item enables 용해")
	chrome._multi_supported = false
	chrome._multi = false
	check(chrome._mode_visibility("")[CHROME.DELETE_BUTTON], "packs without the branch keep the old Btn_Delete")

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

func tap_slot(view: RefCounted, reference: String) -> bool:
	var control: Variant = view._hits.get(reference, {}).get("control")
	if not control is Control or not (control as Control).is_visible_in_tree(): return false
	await tap((control as Control).get_global_transform_with_canvas() * ((control as Control).size * 0.5))
	return true

func check_shown(view: RefCounted, reference: String) -> bool:
	var slot: Variant = view._hits.get(reference, {}).get("native_slot_scene")
	if not slot is Node2D: return false
	var mark: Variant = slot.source_nodes.get(SLOTS.CHECK)
	return mark is CanvasItem and (mark as CanvasItem).is_visible_in_tree()

func refs_for(world: Node, item_id: int) -> Array:
	var found: Array = []
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if int(entry.get("record", {}).get("source_item_class_id", 0)) == item_id: found.append(str(entry.name) + "@@@" + uid)
	found.sort()
	return found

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
	var record: Dictionary = world.source_item_definition(WEAPON).get("native_record", {})
	check(not record.is_empty(), "original weapon definition")
	var staged: Dictionary = SUPPLY.stage(world, [{"item_class_id":WEAPON,"amount":3,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero","controls_test_origin":"multi dissolve"})
	check(staged.get("ok", false) and world._save_game(false, staged.overrides) == OK, "three genuine weapons granted and saved")
	if not staged.get("ok", false):
		world.free()
		return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world._publish_player_hud(false)
	hud.refresh_inventory(world.inventory)
	var weapons: Array = refs_for(world, WEAPON)
	check(weapons.size() == 3, "three physical weapons")
	hud.call("_navigate", "inventory")
	await frames(15)
	check(controller.inventory_is_open(), "the original bag opens")
	var bag: Node = hud.get("lineage_inventory_ui")
	if not bag.get("selected_item").is_empty(): bag.set("selected_item", "")
	var view: RefCounted = controller.get("_inventory_view")
	view._chrome.refresh_selected_controls(view._inventory_scene)
	await frames(3)
	check(view._chrome.multi_supported(), "the pack admits the original multi-select branch")
	check(find_source(root, MEMBER, CHROME.DELETE_MULTI) != null and find_source(root, MEMBER, CHROME.DELETE_BUTTON) == null, "Btn_Delete_Multi stands in Btn_Delete's place with nothing selected")
	check(await tap_source(MEMBER, CHROME.DELETE_MULTI) and view.multi_pending(), "tapping Btn_Delete_Multi enters 일괄 용해")
	await frames(3)
	check(find_source(root, MEMBER, CHROME.MULTI_CANCEL) != null and find_source(root, MEMBER, CHROME.DISSOLVE_BUTTON) != null and find_source(root, MEMBER, CHROME.LOCK_BUTTON) == null and find_source(root, MEMBER, CHROME.SORT_BUTTON) == null, "Nd_Sub 취소/용해 replace the bottom row")
	check(find_source(root, MEMBER, CHROME.DISSOLVE_DISABLED) != null, "용해 shows its disabled art with nothing checked")
	var kept: String = weapons[2]
	for reference: String in [weapons[0], weapons[1], kept]:
		check(await tap_slot(view, reference), "slot tap " + reference)
	await frames(3)
	check(check_shown(view, weapons[0]) and check_shown(view, weapons[1]) and check_shown(view, kept), "every tapped weapon shows Sp_Check")
	check(str(bag.get("selected_item")).is_empty(), "taps check items instead of selecting one")
	check(await tap_slot(view, kept), "uncheck tap")
	await frames(3)
	check(not check_shown(view, kept) and view._chrome.checked_references() == [weapons[0], weapons[1]], "a second tap unchecks")
	check(find_source(root, MEMBER, CHROME.DISSOLVE_NORMAL) != null, "용해 is enabled with checked items")
	var saved: String = FileAccess.get_sha256(world.save_path())
	check(await tap_source(MEMBER, CHROME.DISSOLVE_BUTTON) and controller.dissolve_confirm_is_open(), "용해 opens the original confirmation")
	var popup: RefCounted = controller._dissolve_popup
	var uids: Array = [weapons[0].get_slice("@@@", 1), weapons[1].get_slice("@@@", 1)]
	check(popup._uids == uids, "the confirmation holds exactly the checked weapons")
	var quote: Dictionary = DISSOLVE.dissolve_quote(world, uids)
	var yes: Node = popup._scene.find_child("Btn_Yes", true, false)
	await tap(center_of(yes))
	await frames(5)
	check(not controller.dissolve_confirm_is_open(), "확인 closes the confirmation")
	check(not world.item_instances.has(uids[0]) and not world.item_instances.has(uids[1]) and world.item_instances.has(kept.get_slice("@@@", 1)), "only the checked weapons are dissolved")
	check(saved != FileAccess.get_sha256(world.save_path()) and int(DISSOLVE.stacks_of(world, int(quote.output_item_class_id)).total) == int(quote.total), "the original powder is saved once")
	check(not view.multi_pending() and find_source(root, MEMBER, CHROME.DELETE_MULTI) != null, "a finished dissolve leaves the mode")
	check(await tap_source(MEMBER, CHROME.DELETE_MULTI) and view.multi_pending(), "re-enter 일괄 용해")
	check(await tap_slot(view, kept), "check the remaining weapon")
	check(await tap_source(MEMBER, CHROME.MULTI_CANCEL) and not view.multi_pending(), "취소 leaves the mode")
	await frames(3)
	check(not check_shown(view, kept) and world.item_instances.has(kept.get_slice("@@@", 1)), "cancel clears the check and keeps the item")
	hud.call("_close_workspace")
	controller.close_inventory()
	world.free()
	await frames(3)
