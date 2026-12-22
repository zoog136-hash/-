extends SceneTree
## Moving between windows keeps the player's place. The navigation memory and
## the safe area are checked without the pack. With the original 523 UI on
## actual Main, real touches and keys open windows over the bag and close them
## again: each X or Escape closes the topmost window only, and the bag keeps
## its selected item. The TWILIGHT title row (지역 이동, ← 뒤로, 메뉴) belongs to
## the pack-free windows: original windows have their own X.
const QA = preload("res://tests/qa_class_selection.gd")
const NavigationMemory = preload("res://scripts/ui/navigation_memory.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TOP = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const POTION := 380
const SafeArea = preload("res://scripts/ui/safe_area.gd")
var failures: Array[String] = []
var checks: int = 0
var option_writes: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("UI_NAVIGATION FAIL: " + message)

func frames(n: int = 5) -> void:
	for i: int in range(n):
		await process_frame

func tap(control: Control, label: String) -> void:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		check(false, label + " is on the screen")
		return
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * .5)
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await frames(8)

func escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)
	await frames(8)

func original(scene: Node, offset: int) -> Control:
	var node: Variant = scene.source_nodes.get(offset) if is_instance_valid(scene) else null
	return node.get_meta("source_button")._input_area if is_instance_valid(node) and node.has_meta("source_button") else null

## The window's own X: its shown button that closes it.
func close_button(window: RefCounted) -> Control:
	for node: Node in window._scene.find_children("*", "Node2D", true, false):
		var button: Variant = node.get_meta("source_button") if node.has_meta("source_button") else null
		if is_instance_valid(button) and node.is_visible_in_tree() and str(button._activation.get_method()) in ["_close_requested", "_close"]: return button._input_area
	return null

func open_tile(hud: Node, ui: Node, name: String) -> void:
	await tap(original(ui._menu_scene, TOP.ALL), "HUD menu button")
	var tile: Control = hud.workspace.find_child("MenuTile_" + name, true, false)
	if tile != null:
		hud.menu_scroll_view.ensure_control_visible(tile)
		await frames()
	await tap(tile, name + " tile")

func _run() -> void:
	var nav = NavigationMemory.new()
	nav.enter("menu", "inventory")
	check(nav.has_history() and nav.back() == "menu", "navigation stack pop")
	check(not nav.has_history(), "pop consumes one entry")
	nav.enter("menu", "skills")
	nav.enter("skills", "inventory")
	nav.returning = true
	nav.enter("inventory", "skills")
	nav.returning = false
	check(nav.back() == "skills" and nav.back() == "menu", "return never creates a loop")
	nav.enter("quickbind", "skills")
	nav.enter("dialogue", "inventory")
	check(not nav.has_history(), "transient screens without replay context are excluded")
	nav.enter("menu", "inventory")
	nav.clear_history()
	check(not nav.has_history(), "explicit close clears history")

	var controls := Control.new()
	root.add_child(controls)
	var option := OptionButton.new()
	option.name = "GameplaySetting"
	option.add_item("A")
	option.add_item("B")
	option.item_selected.connect(func(_index: int) -> void: option_writes += 1)
	controls.add_child(option)
	option.select(1)
	nav.capture("settings", controls)
	option.select(0)
	nav.restore("settings", controls)
	check(option_writes == 0 and option.selected == 0, "navigation must not replay gameplay option signals")
	controls.queue_free()
	await process_frame

	var full: Rect2 = root.get_visible_rect()
	check(SafeArea._usable(full, Rect2(-20,-20,full.size.x+40,full.size.y+40)) == full, "safe area clips to viewport")
	check(SafeArea._usable(full, Rect2(99999,99999,10,10)) == full, "invalid safe area falls back to full viewport")

	var mounted: bool = PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	if mounted: await _original_windows()
	print("UI_NAVIGATION_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, mounted, "original windows over the bag on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _original_windows() -> void:
	check(not FileAccess.file_exists("user://twilight_v20_save.json"), "isolated profile")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	await frames(8)
	check(QA.enter_game(world), "class selection completes")
	await QA.wait_for_aden_source(self, world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	var hud: Node = world.hud
	var ui: Node = hud.original_main_ui_controller
	world.catalog_db["아이템"].append(world.source_item_definition(POTION).get("native_record", {}))
	world._index_catalog_item_sources()
	check(SUPPLY.commit(world, [{"item_class_id":POTION,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "a bag item to select")
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	await frames(20)
	var reference: String = ""
	for id: String in world.item_instances:
		if int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) == POTION: reference = str(world.item_instances[id].name) + "@@@" + id
	var bag: Node = hud.lineage_inventory_ui
	var before: Array = [world.gold, world.player.global_position, world.inventory.duplicate(true), world.quickslots.duplicate(true), world.original_skills.catalog.schools.duplicate(true)]

	# Travel has no menu shortcut: the menu offers 기억 장소, teleport NPCs open
	# the original teleport window, and opening it moves and charges nothing.
	await tap(original(ui._menu_scene, TOP.ALL), "HUD menu button")
	check(hud.active_section == "menu" and hud.workspace.visible, "the HUD menu button opens the menu")
	check(not hud.workspace.teleport_button.is_visible_in_tree() and hud.workspace.find_child("MenuTile_memory_places", true, false) != null, "the original menu has 기억 장소, not our 지역 이동 shortcut")
	hud._close_workspace()

	# A notch and a bottom bar injected into the safe area.
	var full: Rect2 = root.get_visible_rect()
	var inset := Rect2(full.position + Vector2(48,24), full.size - Vector2(96,56))
	root.set_meta("twilight_test_safe_rect", inset)
	hud.toggle_menu()
	await frames()
	var panel := Rect2(hud.workspace.position, hud.workspace.size * hud.workspace.scale)
	check(hud.workspace.visible and inset.grow(.5).encloses(panel), "menu fits injected notch and bottom safe area")
	hud.workspace.position = Vector2(-1000,-1000)
	hud.workspace._keep_title_visible()
	panel = Rect2(hud.workspace.position, hud.workspace.size * hud.workspace.scale)
	check(inset.grow(.5).encloses(panel), "dragged inset window remains usable")
	root.remove_meta("twilight_test_safe_rect")
	hud._close_workspace()

	hud.open_npc_teleport()
	await frames(8)
	check(ui.teleport_window_is_open() and hud.active_section == "teleport" and not hud.workspace.visible, "a teleport NPC opens the original teleport window")
	check(world.gold == before[0] and world.player.global_position == before[1], "opening teleport never travels or spends currency")
	await escape()
	check(not ui.teleport_window_is_open() and hud.active_section.is_empty(), "Escape closes it to the field")

	for route: Array in [["settings","options"],["titles","titles"],["log","combat_log"]]:
		var name: String = str(route[0])
		for way: String in ["X","Escape"]:
			if not hud.original_inventory_is_open(): await tap(original(ui._menu_scene, TOP.INVENTORY), "HUD bag button")
			check(hud.original_inventory_is_open(), "the bag opens")
			if bag.selected_item != reference: await tap(ui._inventory_view._hits.get(reference, {}).get("control"), "bag item")
			check(bag.selected_item == reference, "a tap selects the item")
			check(ui.inventory_is_topmost(), "the bag alone is the topmost window")
			if name == "log":
				# The original menu has no 전투 기록 tile. The HUD chat button opens it
				# while no section is active: with the bag open, after another window closed.
				await open_tile(hud, ui, "settings")
				await tap(close_button(ui.feature_window("options")), "settings X")
				check(hud.active_section.is_empty() and hud.original_inventory_is_open(), "back to the bag")
				await tap(ui._quickslot_view._chat_button, "HUD chat button")
			else: await open_tile(hud, ui, name)
			var window: RefCounted = ui.feature_window(route[1])
			var label: String = "%s by %s" % [name, way]
			if window == null or not window.is_open():
				check(false, "%s opens over the bag" % name)
				continue
			check(hud.original_inventory_is_open() and not ui.inventory_is_topmost(), label + ": the bag stays open under the window")
			check(not hud.workspace.back_button.is_visible_in_tree() and not hud.workspace.compact_menu_button.is_visible_in_tree(), label + ": the original window has no TWILIGHT title row")
			if way == "X": await tap(close_button(window), name + " X")
			else: await escape()
			check(not window.is_open() and hud.active_section.is_empty() and not hud.workspace.visible, label + ": only that window closes, back to the field")
			check(hud.original_inventory_is_open() and bag.selected_item == reference, label + ": the bag is still open with the same item selected")
			if way == "Escape":
				await escape()
				check(not hud.original_inventory_is_open(), label + ": a second press closes the bag")

	# The menu itself over the bag: one press, one window.
	await tap(original(ui._menu_scene, TOP.INVENTORY), "HUD bag button")
	await tap(original(ui._menu_scene, TOP.ALL), "HUD menu button")
	await escape()
	check(not hud.workspace.visible and hud.original_inventory_is_open(), "Escape closes the menu and leaves the bag open")
	await escape()
	check(not hud.original_inventory_is_open(), "and then the bag")
	# The world map has its own close and opens over the bag too.
	await tap(original(ui._menu_scene, TOP.INVENTORY), "HUD bag button")
	ui.toggle_world_map()
	await frames(8)
	check(ui.world_map_is_open() and hud.original_inventory_is_open() and not ui.inventory_is_topmost(), "the world map opens over the bag")
	await escape()
	check(not ui.world_map_is_open() and hud.original_inventory_is_open(), "Escape closes the world map and leaves the bag open")
	# A notice drawn over every window is not a window.
	check(ui.show_loot_notice("알림", Color.WHITE) and ui._loot_notice.is_visible_in_tree(), "a notice is on the screen")
	await escape()
	check(not hud.original_inventory_is_open(), "Escape under a notice closes the bag")
	hud._close_workspace()
	check(not hud.navigation_memory.has_history(), "explicit close resets navigation stack")
	check(world.inventory == before[2] and world.quickslots == before[3] and world.original_skills.catalog.schools == before[4], "navigation preserves inventory, quickslots and elemental schools")
	check(world.gold == before[0] and world.quickslots.size() == 50, "gold and the fifty quickslots are unchanged")
	world.queue_free()
	await frames(2)
