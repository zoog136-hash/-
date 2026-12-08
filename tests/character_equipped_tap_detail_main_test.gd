extends SceneTree
## User 2026-12-08 (phone, OTA 523.1316): in 캐릭터 정보 (장비 정보 tab,
## 1SET/2SET/3SET) a touch on an equipped item must open its item detail,
## the same original item detail the bag (가방) opens (the original 523
## ToolTipScene has CharacterInfo_ToolTip_Layout for exactly this).
## Actual Main with the original 523 pack (-- --source523-pack=<dir>): a
## weapon is granted and equipped through the bag's own activation, the
## original CharacterInfo_All equipment page is opened through the HUD's
## character caller, and a real screen touch (InputEventScreenTouch via
## root.push_input) lands on the Slot_Weapon Common_Slot. The original item
## detail must then be open for that physical item (name@@@instance_id) with
## its name, and a touch on its 해 제 button must still unequip it. A touch on
## the detail's close button closes it and leaves the character window open.
## Without the pack (CI) the test reports SKIPPED. user:// is put back.
const QA = preload("res://tests/qa_class_selection.gd")
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("CHARACTER_EQUIPPED_TAP_DETAIL_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func args() -> PackedStringArray: return OS.get_cmdline_user_args()

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5) if is_instance_valid(control) else Vector2.INF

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

## The visible input area of the original button whose activation is
## `method` bound to `bound`.
func button_for(node: Node, method: String, bound: Array) -> Control:
	var source: Variant = node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source):
		var callback: Callable = source._activation
		if callback.is_valid() and str(callback.get_method()) == method and callback.get_bound_arguments() == bound and source._input_area.is_visible_in_tree():
			return source._input_area
	for child: Node in node.get_children():
		var found: Control = button_for(child, method, bound)
		if found != null: return found
	return null

func tooltip_button(path: String) -> Control:
	var tip: RefCounted = hud.original_main_ui_controller.item_tooltip()
	if tip == null or not hud.original_main_ui_controller.item_tooltip_is_open(): return null
	var located: Dictionary = TREE.locate(tip._scene, tip._out, path)
	if not located.get("ok", false): return null
	var node: Variant = located.player.source_nodes.get(located.offset)
	var button: Variant = node.get_meta("source_button", null) if is_instance_valid(node) else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	return area if area is Control and (area as Control).is_visible_in_tree() else null

## Grants one original weapon the knight can wear and equips it through the
## bag's own activation (the same route a second tap on the bag slot runs).
func equip_weapon() -> String:
	var bag: Control = hud.lineage_inventory_ui
	var tried: int = 0
	for raw: Variant in w.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var row: Dictionary = raw
		if w._equipment_slot_base(row) != "weapon": continue
		var source_id: String = str(row.get("sourceId", ""))
		if source_id.is_empty(): continue
		tried += 1
		if tried > 40: break
		var before: Dictionary = w.item_instances.duplicate()
		w._grant_playtest_catalog_variant(source_id, 1)
		var id: String = ""
		for key: String in w.item_instances:
			if not before.has(key): id = key
		if id.is_empty(): continue
		var reference: String = str(w.item_instances[id].get("name", "")) + "@@@" + id
		w._update_hud(); hud.refresh_inventory(w.inventory)
		await frames(2)
		bag._select_item(reference)
		bag._activate_selected()
		await frames(3)
		if str(w.equipped_items.get("weapon", {}).get("instance_id", "")) == id:
			evidence["equip_attempts"] = tried
			return reference
	evidence["equip_attempts"] = tried
	return ""

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280, 720)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	var skipped: bool = false
	if check(QA.enter_game(w, "기사"), "actual Main map entry"):
		hud = w.hud
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		w.level = 85
		await frames(10)
		var controller: Variant = hud.get("original_main_ui_controller")
		var native: bool = is_instance_valid(controller) and controller.get("_character_view") != null and controller.has_method("item_tooltip")
		evidence["original_character_window"] = native
		if not native:
			skipped = true
		else:
			await exercise(controller)
	if is_instance_valid(w): w.queue_free()
	await frames(4)
	restore_user("user://")
	if skipped:
		print("CHARACTER_EQUIPPED_TAP_DETAIL_SKIP original 523 UI pack absent (pass -- --source523-pack=<dir>)")
		print("CHARACTER_EQUIPPED_TAP_DETAIL_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"checks":0,"failures":[]}))
		quit(0)
		return
	print("CHARACTER_EQUIPPED_TAP_DETAIL_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func exercise(controller: Node) -> void:
	var reference: String = await equip_weapon()
	if not check(not reference.is_empty(), "a weapon is equipped through the bag's activation"): return
	evidence["reference"] = reference
	var id: String = reference.get_slice("@@@", 1)
	if hud.original_inventory_is_open() and controller.has_method("close_inventory"): controller.close_inventory()
	controller.close_item_tooltip()
	hud._close_workspace()
	await frames(3)
	hud.open_character()
	await frames(6)
	if not check(controller.character_is_open(), "the original CharacterInfo_All opens: " + str(hud.original_main_ui_status.get("character_equipment", {}))): return
	var view: RefCounted = controller.get("_character_view")
	var slot: Control = button_for(view.presentation().scene, "activate", ["weapon"])
	if not check(slot != null, "the equipped Slot_Weapon has a touch target"): return
	var at: Vector2 = center(slot)
	evidence["slot_point"] = [at.x, at.y]
	if not check(root.get_visible_rect().grow(-2).has_point(at), "the equipped slot is on screen"): return
	check(not controller.item_tooltip_is_open(), "no detail before the touch")
	await tap(at)
	var tip: RefCounted = controller.item_tooltip()
	var opened: bool = controller.item_tooltip_is_open()
	evidence["detail_open"] = opened
	evidence["detail_reference"] = str(tip.reference) if tip != null else ""
	evidence["detail_member"] = str(tip.last_result.get("member", "")) if tip != null else ""
	evidence["message"] = str(hud.message_label.text)
	if not check(opened, "a touch on the equipped weapon opens the original item detail"): return
	check(str(tip.reference) == reference, "the detail shows that physical weapon (%s, got %s)" % [reference, str(tip.reference)])
	check(str(tip.reference).get_slice("@@@", 1) == id, "the detail carries the equipped instance id")
	check(str(tip.last_result.get("member", "")) == "UI/ToolTip/ToolTip_HudType_Right.csb", "it is the bag's own item detail (ToolTip_HudType_Right), got " + str(tip.last_result.get("member", "")))
	check(controller.character_is_open(), "the character window stays open under the detail")
	check(str(w.equipped_items.get("weapon", {}).get("instance_id", "")) == id, "a tap does not unequip")
	if "--screenshot" in args() or args().has("--shot"):
		await frames(6)
		var image: Image = root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute("/tmp/claude-0/s/712374771618/scratchpad/equiptap")
		image.save_png("/tmp/claude-0/s/712374771618/scratchpad/equiptap/character_equipped_detail.png")
	# The detail's own close button closes it; the character window remains.
	var close: Control = tooltip_button("Btn_Close")
	evidence["close_button"] = close != null
	if close != null:
		await tap(center(close))
		check(not controller.item_tooltip_is_open(), "the detail's close button closes it")
		check(controller.character_is_open(), "closing the detail keeps the character window")
	# The detail's 해 제 (the bag's own use action) still unequips.
	controller.close_item_tooltip()
	await frames(2)
	slot = button_for(view.presentation().scene, "activate", ["weapon"])
	if slot == null: return
	await tap(center(slot))
	if not check(controller.item_tooltip_is_open(), "a second touch opens the detail again"): return
	var use: Control = tooltip_button("ToolTip_Button/Repair_On/Button")
	if not check(use != null, "the detail has the bag's 해 제 button for the equipped weapon"): return
	await tap(center(use))
	await frames(4)
	check(w.equipped_items.get("weapon", {}).is_empty(), "a touch on the detail's 해 제 unequips the weapon")
	check(int(w.inventory.get(reference.get_slice("@@@", 0), 0)) > 0 and w.item_instances.has(id), "the unequipped weapon stays in the bag with its id")
