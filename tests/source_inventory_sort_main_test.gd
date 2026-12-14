extends "res://tests/source_inventory_controls_main_test.gd"
## Exact 523 data and installed original UI, with a disposable character.
const MENU = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const WALLET_ID := 3631
const WEAPON_ID := 326
const POTION_ID := 237
const MATERIAL_ID := 366
const EARLY_DEADLINE := 117534
const LATE_DEADLINE := 122814

func result_marker() -> String:
	return "SOURCE_INVENTORY_SORT_MAIN_RESULT"

func run() -> void:
	var archive: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	root.size = Vector2i(2408, 1080)
	if ck(not archive.is_empty() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(), "original source tables and UI configured before startup") \
			and ck(not FileAccess.file_exists("user://twilight_v20_save.json"), "disposable Main profile"):
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.set_process(false)
		w.save_timer = -100000
		if ck(QA.enter_game(w), "normal Main entry"):
			await frames()
			w.field_population.set_process(false)
			w.player.set_physics_process(false)
			h = w.hud
			bag = h.lineage_inventory_ui
			await _check_sort()
		w.queue_free()
		await frames()
	print(result_marker()," ",JSON.stringify({"checks": checks, "failures": failures, "viewport": str(root.size)}))
	quit(0 if failures.is_empty() else 1)

func _check_sort() -> void:
	if not ck(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned 523 definitions active at boot"): return
	var installed: Array = w.catalog_db.get("아이템", [])
	for id: int in [WEAPON_ID, MATERIAL_ID, POTION_ID, EARLY_DEADLINE, LATE_DEADLINE]:
		var original: Dictionary = w.source_item_definition(id).get("native_record", {})
		if not ck(not original.is_empty(), "pinned original item %d" % id): return
		if w._catalog_item_from_source_id(str(original.sourceId)).is_empty(): installed.append(original)
	w._index_catalog_item_sources()
	if not ck(grant(MATERIAL_ID, 4, "stable first") and grant(MATERIAL_ID, 3, "stable second") \
			and grant(POTION_ID, 6, "potion") and grant(WEAPON_ID, 1, "weapon", 3) and grant(WALLET_ID, 4, "wallet") \
			and grant(EARLY_DEADLINE, 1, "earlier original deadline") and grant(LATE_DEADLINE, 1, "later original deadline"), "real owned items issued"): return
	# Use real distinct physical equipment. UI52 no longer depends on a
	# legacy catalog with 48 plain material rows to make both grids scroll.
	if not ck(grant(WEAPON_ID, 60, "scroll rows"), "crowded bag for both layouts"): return
	w.mark_ownership_changed()
	w._publish_player_hud(false)
	h.refresh_inventory(w.inventory)
	controller = h.original_main_ui_controller
	if not await tap(area(controller._menu_scene.source_nodes[MENU.INVENTORY]), "original inventory button"): return
	await frames()
	if not ck(h.original_inventory_is_open(), "original bag opens"): return
	view = controller._inventory_view
	var weapon: String = ""
	var potion: String = ""
	var earlier: String = ""
	var later: String = ""
	var materials: Array[String] = []
	for uid: String in w.item_instances:
		var entry: Dictionary = w.item_instances[uid]
		var reference: String = str(entry.name) + "@@@" + uid
		match int(entry.get("record", {}).get("source_item_class_id", 0)):
			WEAPON_ID: weapon = reference
			POTION_ID: potion = reference
			MATERIAL_ID: materials.append(reference)
			EARLY_DEADLINE: earlier = reference
			LATE_DEADLINE: later = reference
	potion = str(bag._grouped_bag_references.get(potion, potion))
	var wallet: String = SUPPLY.coin_wallet(WALLET_ID)
	if not ck(not weapon.is_empty() and not potion.is_empty() and materials.size() == 2 and bag.sorted_references.has(wallet), "exact gear, potion, same-name stacks and wallet listed"): return
	if not ck(not earlier.is_empty() and not later.is_empty(),"two genuine items have different original deletion dates"):return
	w._set_item_locked(materials[1], true)
	w.quickslots[0] = {"kind": "item", "id": potion.get_slice("@@@", 0), "instance_id": potion.get_slice("@@@", 1)}
	w.deferred_save.cancel()
	if not ck(w._save_game(true) == OK, "unsorted order is saved for comparison"): return
	# Normalize any original starter stacks once before taking the comparison.
	w._load_game(true)
	await frames()
	if not h.original_inventory_is_open(): h.toggle_inventory(); await frames()
	var original_order: Array = bag.sorted_references.duplicate()
	if not ck(original_order.has(potion) and original_order.has(weapon) and original_order.has(materials[0]) and original_order.has(materials[1]), "the exact selected test rows survive initial reload"): return
	var stable: bool = original_order.find(materials[0]) < original_order.find(materials[1])
	if not ck(w._save_game(true) == OK, "persist the normalized original order for a later reload"): return
	w.deferred_save_enabled = true
	var owned: Dictionary = w.inventory.duplicate(true)
	var physical: Dictionary = w.item_instances.duplicate(true)
	var quickslots: Array = w.quickslots.duplicate(true)
	var disk: String = hash_file()
	var footer:=_texts()
	if not ck(footer[0].contains("/") and footer[1].contains("%"), "original count and HUD weight mounted"):return
	for columns: int in [4, 8]:
		if columns == 8:
			if not await tap(native_button(Chrome.EXTENSION_BUTTON), "expand the bag"): return
			await frames()
		if not ck(view._native_capacity == columns and await _scroll_bag_down(), "scrolled in the %d-column bag" % columns): return
		if not await tap(native_button(Chrome.SORT_BUTTON), "sort menu"): return
		check_faces(columns)
		if not await tap(native_button(Chrome.SORT_KEYS.expiry), "sort by deletion time"): return
		var dates: Array=bag.sorted_references
		ck(_found_first_slot(earlier), "touch places the actual earlier receipt first")
		ck(dates.find(earlier)>=0 and dates.find(earlier)<dates.find(later) and dates.find(later)<dates.find(weapon),"earliest original date first and undated gear after known dates")
		if not await tap(native_button(Chrome.SORT_KEYS.expiry), "reverse deletion time"): return
		dates=bag.sorted_references
		ck(_found_first_slot(later), "reverse places the actual later receipt first")
		ck(dates.find(later)>=0 and dates.find(later)<dates.find(earlier) and dates.find(earlier)<dates.find(weapon),"deletion date reverses while undated gear stays last")
		if not await tap(native_button(Chrome.SORT_KEYS.weight), "sort by weight"): return
		ck(view._scroll_content.position.y == view._scroll_top and _found_first_slot(bag.sorted_references[0]), "weight sort shows the new top row in the %d-column bag" % columns)
		check_faces(columns)
		var sorted_heavy: Array=bag.sorted_references.duplicate()
		ck(sorted_heavy.find(potion)<sorted_heavy.find(weapon),"six original potions weigh more than the sword in the visible stack order")
		if not await tap(native_button(Chrome.SORT_KEYS.weight), "reverse weight"): return
		var sorted_light: Array=bag.sorted_references
		ck(_found_first_slot(sorted_light[0]) and sorted_light[0]!=sorted_heavy[0], "the first rendered weight slot changes direction")
		ck(sorted_light.find(weapon)<sorted_light.find(potion),"repeat reverses the exact pair by the displayed stack weight")
		if not await tap(native_button(Chrome.SORT_KEYS.category), "sort by item category"): return
		var order: Array = bag.sorted_references
		ck(order.has(potion) and order.find(wallet) < order.find(weapon) and order.find(weapon) < order.find(potion) and order.find(potion) < order.find(materials[0]), "currency, gear, consumable and materials appear in that order")
		ck((order.find(materials[0]) < order.find(materials[1])) == stable, "same item IDs retain their separate acquired order")
		var stage_count: int = int(view.stats.stages)
		var saved_order: Array = w.ui_preferences.inventory_order.duplicate()
		w.deferred_save.cancel()
		if not await tap(native_button(Chrome.SORT_KEYS.category), "repeat unchanged category sort"): return
		ck(view.stats.stages == stage_count and not w.deferred_save.pending() and w.ui_preferences.inventory_order == saved_order, "unchanged repeat avoids scene rebuild and another save")
		if not await tap(native_button(Chrome.SORT_BUTTON), "close sort menu"): return
		ck(_first_keys_match() and _texts()==footer, "original hit keys, count and weight agree after sort")
		await _exercise_tab(columns, weapon, potion)
	ck(w.inventory == owned and w.item_instances == physical and w.quickslots == quickslots and w._item_locked(materials[1].get_slice("@@@", 0), materials[1].get_slice("@@@", 1)), "sorting preserves ownership, enchantment, locks and quickslots")
	ck(hash_file() == disk, "sorting does not rewrite the save on the touch itself")
	var sorted_order: Array = w.ui_preferences.inventory_order.duplicate()
	w._load_game(true)
	await frames()
	if not h.original_inventory_is_open(): h.toggle_inventory(); await frames()
	ck(w.ui_preferences.inventory_order == original_order, "same-owned inventory restores stored order")
	ck(bag.sorted_references == original_order, "same-owned load projects the restored order into the bag")
	ck(_found_first_slot(original_order[0]), "same-owned load also updates the original first slot")
	if not ck(h.original_inventory_is_open(), "original inventory still available after load"): return
	if not view._chrome._sort_open:
		if not await tap(native_button(Chrome.SORT_BUTTON), "sort on reload"): return
	if not await tap(native_button(Chrome.SORT_KEYS.category), "save the sorted order"): return
	var saved: Error = w._save_game(true)
	ck(w.ui_preferences.inventory_order == sorted_order and saved == OK, "write only the final changed order")
	w._load_game(true)
	await frames()
	if not h.original_inventory_is_open(): h.toggle_inventory(); await frames()
	ck(bag.sorted_references == sorted_order and _found_first_slot(sorted_order[0]), "saved sort persists on reload and in the first original slot")

func check_faces(columns: int) -> void:
	var scene: Node2D=view._inventory_scene
	var colors: Array=[]
	for field: String in Chrome.SORT_KEYS:
		var button: Node2D=scene.source_nodes[Chrome.SORT_KEYS[field]]
		var alpha: int=button.get_meta("source_display_color",Color.TRANSPARENT).a8
		colors.append(alpha)
		ck(button.is_visible_in_tree() and alpha>0,"drawn "+field+" button in "+str(columns)+" columns")
	print("SORT_ALPHA ",columns," ",colors)
	ck(scene.source_nodes[Chrome.SORT_BACKGROUND].get_meta("source_display_color",Color.TRANSPARENT).a8>0,"visible sort background")

func _texts() -> Array[String]:
	var result: Array[String]=[]
	for node: Node in [view._inventory_scene.source_nodes[Chrome.CAPACITY_TEXT],controller._menu_scene.source_nodes[MENU.WEIGHT_TEXT]]:
		var text: Node=node.get_meta("source_text")
		result.append(str(text.original_options.text))
	return result

func _first_keys_match() -> bool:
	for i in mini(view._line_offsets.size(),bag.sorted_references.size()):
		var key: String=bag.sorted_references[i]
		if view._authored_assignments.get(view._line_offsets[i])!=key or not view._hits.has(key):return false
		var control: Control=view._hits[key].control
		var center: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
		if view.hit_at(center).get("owned_row",{}).get("reference")!=key:return false
	return true

func _exercise_tab(columns: int, weapon: String, potion: String) -> void:
	if not await tap(native_button(Chrome.TABS["장비"][1]), "equipment filter"):return
	await frames()
	if not ck(bag.category_filter=="장비" and bag.sorted_references.has(weapon) and not bag.sorted_references.has(potion),"only the current filter is projected"):return
	var first: String=bag.sorted_references[0]
	if not await select_reference(first):return
	if not ck(await _scroll_bag_down(),"scroll sorted equipment before repeating"):return
	var before: Array=w.ui_preferences.inventory_order.duplicate()
	var stages: int=view.stats.stages
	w.deferred_save.cancel()
	if not await tap(native_button(Chrome.SORT_BUTTON),"open original sort over equipment"):return
	if not await tap(native_button(Chrome.SORT_KEYS.category),"sort already ordered equipment"):return
	await frames()
	ck(view._scroll_content.position.y==view._scroll_top and _first_keys_match(),"repeat returns to the first original equipment row in %d columns"%columns)
	ck(before==w.ui_preferences.inventory_order and stages==view.stats.stages and not w.deferred_save.pending(),"repeat neither restages nor saves")
	ck(bag.selected_item==first and not bag.item_action_armed(first),"sort keeps the selected reference without arming use")
	await tap(native_button(Chrome.SORT_BUTTON),"close filter sort")
	await tap(native_button(Chrome.TABS["전체"][1]),"all items again")
	await frames()
	ck(bag.sorted_references==before and _first_keys_match(),"return to unfiltered order")
	h.toggle_inventory()
	await frames()
	h.toggle_inventory()
	await frames()
	ck(h.original_inventory_is_open() and _first_keys_match() and bag.sorted_references==before,"reopen keeps the sorted keys")

	if columns==8:
		if not ck(view._hits.has(first), "equipment reachable after reopen"):return
		var ctrl: Control=view._hits[first].control
		var point: Vector2=ctrl.get_global_transform_with_canvas()*(ctrl.size*.5)
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.pressed=true
		event.position=point
		root.push_input(event,true)
		var deadline:=Time.get_ticks_msec()+2050
		while Time.get_ticks_msec()<deadline:await process_frame
		var release:=InputEventScreenTouch.new()
		release.index=0
		release.position=point
		root.push_input(release,true)
		await frames()
		ck(controller.item_tooltip_is_open() and controller.item_tooltip().reference==first,"stationary hold opens that exact physical detail")
		bag.close_item_info()

func _scroll_bag_down() -> bool:
	var start: Vector2 = Vector2.ZERO
	for hit: Dictionary in view._hits.values():
		var control: Control = hit.control
		var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
		if point.y > start.y and not view.hit_at(point).is_empty(): start = point
	if start == Vector2.ZERO: return false
	var press := InputEventScreenTouch.new()
	press.index = 7
	press.pressed = true
	press.position = start
	root.push_input(press,true)
	await process_frame
	var move := InputEventScreenDrag.new()
	move.index = press.index
	move.relative = Vector2(0,-160)
	move.position = start + move.relative
	root.push_input(move,true)
	await process_frame
	var release := InputEventScreenTouch.new()
	release.index = press.index
	release.position = move.position
	root.push_input(release,true)
	await frames()
	return view._scroll_content.position.y < view._scroll_top

func _found_first_slot(reference: String) -> bool:
	var hit: Dictionary = view._hits.get(reference, {})
	var control: Variant = hit.get("control")
	if not is_instance_valid(control): return false
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	return view._authored_assignments.get(view._line_offsets[0]) == reference and view._inside_scroll_view(point)
