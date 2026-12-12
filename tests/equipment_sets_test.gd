extends SceneTree
## 장비 1/2/3SET (original CharacterInfo_EquipInfo Menu_Button, user
## 2026-12-07 "세부 UI까지 전부 적용해"): the SET state is a per-character
## save root (equipment_sets523) that survives save/load, is never shared
## across characters, keeps an unreadable value byte-for-byte, and the
## original Btn_1Set/2Set/3Set taps wear each SET's physical equipment.
##   godot --headless --path <repo> --script res://tests/equipment_sets_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real taps
## Writes a save: runs isolated with a private HOME.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const SETS = preload("res://scripts/loot/equipment_sets523.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const COLLECTIONS = preload("res://scripts/collections/equipment_collection_runtime.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const VIEW = preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const EQUIP_MEMBER := "UI/FloatingUi/CharacterInfo_EquipInfo.csb"
const WEAPON: int = 248
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("EQUIPMENT_SETS_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_model()
	var base: String = arg("--source523-pack=")
	if base.is_empty(): await _offline()
	else: await _real(base)
	print("EQUIPMENT_SETS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original equipment set window on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _model() -> void:
	check(SETS.validate(SETS.default_state()).is_empty(), "the default SET state is valid")
	check(SETS.SAVE_KEY in ACCOUNT.PRIVATE_ROOTS, "SETs are a per-character root, never account shared")
	check(SETS.SAVE_KEY in COLLECTIONS.KNOWN_SAVE_KEYS, "SETs are a known root, not an unknown extra field")
	var json: Variant = JSON.parse_string(JSON.stringify({"schema":1,"active":2,"sets":[{},{"slots":{"weapon":"7"}},{}]}))
	check(SETS.validate(json).is_empty() and SETS.load_state(json).active is int and int(SETS.load_state(json).active) == 2, "a JSON round trip stays valid")
	for bad: Variant in [null, [], {"schema":2,"active":0,"sets":[{},{},{}]}, {"schema":1,"active":3,"sets":[{},{},{}]}, {"schema":1,"active":0,"sets":[{},{}]}, {"schema":1,"active":0,"sets":[{"slots":{"weapon":7}},{},{}]}, {"schema":1,"active":0,"sets":[{"x":1},{},{}]}]:
		check(not SETS.validate(bad).is_empty(), "unreadable SET state refused: " + JSON.stringify(bad))
	check(SETS.capture({"weapon":{"name":"검","instance_id":"5"},"body":{},"ring1":{"name":"반지"}}) == {"weapon":"5"}, "a SET records physical instance ids only")
	var steps: Dictionary = SETS.plan({"weapon":"1","ring1":"3"}, {"weapon":"2","ring2":"3"})
	check(steps.remove == [["weapon","1"],["ring1","3"]] and steps.wear == [["weapon","2"],["ring2","3"]], "switch plan takes off and wears per slot")

func frames(n: int) -> void:
	for i: int in n: await process_frame

## Save/load of the SET root through the real World writer and loader.
func _persistence(world: Node) -> void:
	world.equipment_sets = {"schema":1,"active":1,"sets":[{"slots":{"weapon":"901"}},{"slots":{}},{}]}
	check(world._save_game(true) == OK, "the SET root saves")
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(disk is Dictionary and disk.get(SETS.SAVE_KEY) is Dictionary and disk[SETS.SAVE_KEY].get("sets",[{}])[0].get("slots",{}).get("weapon") == "901", "the save file holds equipment_sets523")
	world.equipment_sets = SETS.default_state()
	world._load_game(true)
	check(world.equipment_set_active() == 1 and world.equipment_sets.sets[0].slots.weapon == "901" and world.equipment_sets_preserved_raw == null, "load restores the saved SETs")
	# An unreadable value (a future schema) is preserved untouched.
	var raw: Dictionary = disk.duplicate(true)
	raw[SETS.SAVE_KEY] = {"schema":7,"future":[1,2,3]}
	var file := FileAccess.open(world.save_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	world._load_game(true)
	check(world.equipment_sets_preserved_raw is Dictionary and world.equipment_set_active() == 0, "an unreadable SET value is held aside")
	check(not world.switch_equipment_set(1).get("ok", false), "switching is refused while the value is preserved")
	check(world._save_game(true) == OK, "other progress still saves")
	var again: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(again is Dictionary and JSON.stringify(again.get(SETS.SAVE_KEY)) == JSON.stringify(JSON.parse_string(JSON.stringify(raw[SETS.SAVE_KEY]))), "the unreadable SET value is written back unchanged")
	# Restore a clean state for any later step.
	world.equipment_sets_preserved_raw = null
	world.equipment_sets = SETS.default_state()
	world._save_game(true)

func _offline() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main enters")
	await frames(3)
	await _persistence(world)
	world.queue_free()
	await frames(3)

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

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func tap_set(index: int) -> bool:
	var node: Node = find_source(root, EQUIP_MEMBER, int(VIEW.EQUIP_SETS[index][0]))
	if node == null: return false
	await tap(center_of(node))
	return true

func worn_weapon(world: Node) -> String:
	var worn: Variant = world.equipped_items.get("weapon")
	return str(worn.get("instance_id", "")) if worn is Dictionary else ""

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
	await _persistence(world)
	var staged: Dictionary = SUPPLY.stage(world, [{"item_class_id":WEAPON,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero","controls_test_origin":"equipment sets"})
	check(staged.get("ok", false) and world._save_game(false, staged.overrides) == OK, "two genuine weapons granted and saved")
	if not staged.get("ok", false):
		world.free()
		return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world._publish_player_hud(false)
	hud.refresh_inventory(world.inventory)
	var uids: Array = []
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == WEAPON: uids.append(uid)
	uids.sort()
	check(uids.size() == 2, "two physical weapons")
	var first: String = uids[0]
	var second: String = uids[1]
	world._equip_reference_in_slot(str(world.item_instances[first].name) + "@@@" + first, "weapon")
	check(worn_weapon(world) == first, "the first weapon is worn")
	hud.call("_navigate", "character")
	await frames(10)
	check(controller.character_is_open(), "the character window opens on 장비")
	var view: RefCounted = controller.get("_character_view")
	check(find_source(root, EQUIP_MEMBER, VIEW.EQUIP_BTN_BG) != null, "the original BtnBg bar is drawn")
	for index: int in 3: check(find_source(root, EQUIP_MEMBER, int(VIEW.EQUIP_SETS[index][0])) != null, "Btn_%dSet is drawn" % (index + 1))
	check(view.equipment_set_shown() == 0, "1SET shows Checked")
	# The same sheet may be published during an attack. The equipment page
	# and current drag survive unchanged receipts, including the back page.
	var first_scene: int = view._scene.get_instance_id()
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(-100, 0)
	view._page_input(drag)
	world._update_hud()
	check(view._page_index == 1 and view._scene.get_instance_id() == first_scene, "unchanged state retains the live second page")
	drag.relative = Vector2(100, 0)
	view._page_input(drag)
	var actual: Dictionary = hud.character_state.duplicate(true)
	var changed := actual.duplicate(true)
	changed.equipped_items.weapon.enhance_level = int(changed.equipped_items.weapon.get("enhance_level", 0)) + 1
	hud.set_character_state(changed)
	var changed_scene: int = view._scene.get_instance_id()
	check(changed_scene != first_scene, "a changed rank refreshes the same physical weapon")
	hud.set_character_state(actual)
	check(view._scene.get_instance_id() != changed_scene, "restored rank refreshes the page again")
	check(await tap_set(1), "tap 2SET")
	await frames(5)
	check(world.equipment_set_active() == 1 and worn_weapon(world) == first and view.equipment_set_shown() == 1, "a first-used SET starts from the current equipment")
	world._equip_reference_in_slot(str(world.item_instances[second].name) + "@@@" + second, "weapon")
	check(worn_weapon(world) == second, "2SET now wears the second weapon")
	check(await tap_set(0), "tap 1SET")
	await frames(5)
	check(world.equipment_set_active() == 0 and worn_weapon(world) == first and view.equipment_set_shown() == 0, "1SET wears its own weapon again")
	check(await tap_set(1), "tap 2SET again")
	await frames(5)
	check(world.equipment_set_active() == 1 and worn_weapon(world) == second, "2SET wears the second weapon again")
	check(world._save_game(true) == OK, "SET switching saves")
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(disk is Dictionary and int(disk.get(SETS.SAVE_KEY, {}).get("active", -1)) == 1 and disk[SETS.SAVE_KEY].sets[0].slots.get("weapon") == first and disk[SETS.SAVE_KEY].sets[1].slots.get("weapon") == second, "both SETs are in the save file")
	hud.call("_close_workspace")
	controller.close_character()
	check(view._equipment_inputs.is_empty(), "closing releases both equipment page snapshots")
	world.free()
	await frames(3)
