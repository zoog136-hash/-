extends "res://tests/quickslot_register523_main_test.gd"
## The original bag closes only by its own X (user report: the bag closed
## whenever another window opened). Actual Main with the original UI pack
## (-- --source523-pack=<dir> --pack=<ui>), real screen touches:
##  - every window opened from the HUD leaves the bag open, and closing that
##    window leaves it open too;
##  - a window over the bag owns its touches there (no bag slot press), a
##    modal window (강화) keeps the bag inert;
##  - with another window opened and closed, a held bag item still drags onto
##    a quick slot; the original skill window still hands its slot to the
##    pointer transfer while the bag is open;
##  - the bag's own X closes it.
## Without the pack only the no-pack contract runs (skipped part reported).
const MARK := "BAG_STAYS_OPEN_RESULT"
const OPENERS := ["toggle_menu", "open_character", "open_skills", "open_quests", "open_item_book", "open_card_change", "open_skill_cards", "open_shop", "open_status_board", "open_attendance", "open_warehouse", "open_combinations", "open_titles523", "open_forge", "open_stat_distribution", "open_equipment_collections"]

func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await frames(30)
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	var original: bool = is_instance_valid(ctl) and ctl.has_method("inventory_is_open")
	if original:
		hud.toggle_inventory()
		await frames(20)
		original = hud.original_inventory_is_open()
		if original: await _exercise(world, hud, ctl)
	evidence["original_bag"] = original
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, original, "original bag with other windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _bag_shown(ctl: Object) -> bool:
	var scene: Variant = ctl._inventory_view.presentation().get("scene")
	return scene is CanvasItem and (scene as CanvasItem).is_visible_in_tree()

func _bag_open(hud: Node) -> void:
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(10)

func _exercise(world: Node, hud: Node, ctl: Object) -> void:
	# 1. any window leaves the bag open, opening and closing
	var stayed: Array = []
	for opener: String in OPENERS:
		await _bag_open(hud)
		hud.call(opener)
		await frames(20)
		var section: String = str(hud.active_section)
		var open_ok: bool = hud.original_inventory_is_open()
		# A TWILIGHT workspace window draws below the bag's layer: the bag is
		# hidden under it, still open.
		if hud.workspace.visible: check(not _bag_shown(ctl), "%s: the bag is hidden under the workspace window" % opener)
		hud._close_workspace()
		await frames(10)
		var close_ok: bool = hud.original_inventory_is_open()
		check(not close_ok or _bag_shown(ctl), "%s: the bag is shown again once the window closed" % opener)
		check(section != "inventory", "%s opens its window (%s)" % [opener, section])
		check(open_ok, "%s leaves the original bag open" % opener)
		check(close_ok, "closing the window of %s leaves the original bag open" % opener)
		if open_ok and close_ok: stayed.append(opener)
		if ctl.has_method("close_feature_windows"): ctl.close_feature_windows()
	evidence["stayed"] = stayed.size()
	# 2. a window over the bag owns its pixels
	await _bag_open(hud)
	var item: String = registrable_item(world)
	var start: Vector2 = await visible_bag_point(world, hud, item)
	if check(start.is_finite() and not hud.original_inventory_hit_at(start).is_empty(), "a bag slot answers a touch while only the bag is open"):
		hud.open_quests()
		await frames(20)
		var covered: bool = ctl.has_method("inventory_covered_at") and ctl.inventory_covered_at(start)
		evidence["quest_covers_slot"] = covered
		if covered:
			check(hud.original_inventory_hit_at(start).is_empty(), "the window opened over the bag owns the touch on the covered slot")
			touch(start, true)
			await frames(2)
			check(str(hud.pointer_transfer.source.get("from", "")) != "inventory", "a press on the covered slot never picks up the bag item")
			touch(start, false)
			await frames(4)
		check(hud.original_inventory_is_open(), "the bag is still open under the window")
		hud._close_workspace()
		await frames(10)
		check(hud.original_inventory_is_open() and not hud.original_inventory_hit_at(start).is_empty(), "with the window closed the bag slot answers again")
	# 3. a modal window keeps the bag inert
	world.inventory["갑옷 마법 주문서 (각인)"] = 5
	world._sync_item_instances()
	world._update_hud()
	await _bag_open(hud)
	var scroll: String = ""
	for key: String in world.inventory:
		if key.begins_with("갑옷 마법 주문서"): scroll = key
	if not scroll.is_empty():
		world._on_inventory_item_activated(scroll)
		await frames(20)
		if ctl.has_method("enchant_window_is_open") and ctl.enchant_window_is_open():
			check(hud.original_inventory_is_open(), "the 강화 window opens over the bag; the bag stays open")
			if start.is_finite(): check(hud.original_inventory_hit_at(start).is_empty(), "the modal 강화 window keeps the bag inert")
			ctl.close_enchant_window()
			hud._close_workspace()
			await frames(10)
			check(hud.original_inventory_is_open(), "closing the 강화 window leaves the bag open")
	# 4. bag -> quick slot after another window was opened and closed
	await _bag_open(hud)
	var target: int = empty_visible(world, hud)
	start = await visible_bag_point(world, hud, item)
	if check(start.is_finite() and target >= 0, "a registrable bag item and an empty quick slot"):
		var to: Vector2 = center(slot_control(hud, target))
		await gesture(start, to, L.TOUCH_HOLD_SECONDS + 0.2)
		var entry: Dictionary = world.quickslots[hud.quickslot_index(target)]
		check(str(entry.get("kind", "")) == "item" and str(entry.get("id", "")) == item, "the held bag item still registers on the quick slot (%s)" % JSON.stringify(entry))
	# 5. skill window with the bag open
	await _bag_open(hud)
	hud.open_skills()
	await frames(30)
	if ctl.has_method("skill_window_is_open") and ctl.skill_window_is_open():
		check(hud.original_inventory_is_open(), "the original skill window opens with the bag open")
		var found: Vector2 = Vector2.INF
		for y: int in range(160, 760, 20):
			for x: int in range(200, 1100, 40):
				if not hud.original_skill_window_hit_at(Vector2(x, y)).is_empty() and hud.original_inventory_hit_at(Vector2(x, y)).is_empty():
					found = Vector2(x, y); break
			if found.is_finite(): break
		if check(found.is_finite(), "an original skill window slot outside the bag"):
			touch(found, true)
			await frames(2)
			check(str(hud.pointer_transfer.source.get("from", "")) == "skill", "the skill slot press is the pointer transfer's skill source")
			touch(found, false)
			await frames(6)
		# The skill window lies over the bag: the HUD bag button brings the
		# bag back on top instead of closing it; pressed again it closes.
		start = await visible_bag_point(world, hud, item)
		var covered_slot: Vector2 = Vector2.INF
		for slot: Variant in ctl._inventory_view._hits.values():
			var control: Variant = slot.get("control")
			if control is Control and (control as Control).is_visible_in_tree():
				var at: Vector2 = (control as Control).get_global_transform_with_canvas() * ((control as Control).size * 0.5)
				if ctl.inventory_covered_at(at): covered_slot = at; break
		if covered_slot.is_finite():
			check(hud.original_inventory_hit_at(covered_slot).is_empty(), "the skill window over the bag owns the covered slot")
			hud.toggle_inventory()
			await frames(6)
			check(hud.original_inventory_is_open() and not hud.original_inventory_hit_at(covered_slot).is_empty(), "the bag button brings the covered bag back on top without closing it")
			hud.toggle_inventory()
			await frames(6)
			check(not hud.original_inventory_is_open(), "pressed again with the bag on top, the bag button closes it")
		ctl.close_skill_window()
		hud._close_workspace()
		await frames(10)
	# 6. the bag's own X closes it
	await _bag_open(hud)
	ctl._inventory_view._on_native_closed()
	await frames(10)
	check(not hud.original_inventory_is_open(), "the bag's X closes the bag")
