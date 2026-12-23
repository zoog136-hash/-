extends "res://tests/quickslot_register523_main_test.gd"
## Finger transfers between the bag and the quick slots on actual Main, for the
## original bag (pack) and the pack-free bag. Rewritten 2026-12-23 from the test
## of the previous bag; the assertions that left it are held by:
##  - registering, long hold, page swipe, AUTO pulls: quickslot_register523_main_test, quickslot_slight_pull_test
##  - canceled touch, exact skill drop: quickslot_slight_pull_test, skill_drag_register_hitch_main_test
##  - buying and selling: store_sell523_test, shop_purchase523_test
##  - card selection before 적용: native_primary_card_scroll_main_test
##  - two same-name weapons: equipment_sets_test; bag order: source_bag_detail_entry_main_test
##  - warehouse drags and counts: warehouse_item_forms_main_test, original_ui_storage_window_test
##  - bag width and columns: bag_detail_buttons_phone_test; reused cells: source_inventory_touch_scroll_test
## "A material cannot replace a binding" is no longer a rule (any owned item may
## take a slot, world._quickslot_registration_error): an item not in the bag is
## refused instead. "A lock does not stop ordinary use" was reversed on purpose
## (2026-11-27, 4fe980164): a quick slot refuses a locked item.
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SWORD := 702
const EARRING := 632
const WEAPON_SCROLL := 6401
var world: Node
var hud: Node
var item: String = ""
var used: Array = []

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280,720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"):
		finish(world)
		return
	world._clear_monsters()
	await frames(30)
	world.player.set_physics_process(false)
	hud = world.hud
	item = registrable_item(world)
	if check(not item.is_empty(), "a registrable consumable"):
		clear_slots()
		hud.inventory_item_activated.connect(func(reference: String) -> void: used.append(reference))
		await bag_drags()
		await slot_drags()
		await layouts()
		skill_cooldown()
		locks()
		worn_slots()
	finish(world)

func clear_slots() -> void:
	world._normalize_quickslots()
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.ui_preferences.edited_quickslots[world.job_class] = true
	world.ui_preferences.quickslot_pages[world.job_class] = [0,0]
	world._update_hud()

func held() -> int: return int(world.inventory.get(item,0))

func idle() -> bool:
	var pointer: Node = hud.pointer_transfer
	return pointer.pointer == -2 and not pointer.preview.visible and not pointer.remove_target.visible

func bag_open() -> bool:
	return hud.original_inventory_is_open() or hud.lineage_inventory_ui.is_visible_in_tree() and hud.lineage_inventory_ui.inventory_panel.visible

## Holds the finger at `at` past the pickup time and moves it: the drag is live.
func lift(at: Vector2, by: Vector2) -> void:
	touch(at,true)
	hud.pointer_transfer.pressed_at -= int(L.TOUCH_HOLD_SECONDS*1000.0)+100
	await frames(2)
	drag(at+by,by)
	await frames(2)

func slot_point(visible: int) -> Vector2: return center(slot_control(hud,visible))

func bag_drags() -> void:
	hud.toggle_inventory()
	await frames(30)
	evidence["bag"] = "original" if hud.original_inventory_is_open() else "twilight"
	var start: Vector2 = await visible_bag_point(world,hud,item)
	if not check(start.is_finite(), "the item has a slot in the open bag"): return
	var count: int = held()
	var empty: Array = world.quickslots.duplicate(true)
	var at: Vector2 = world.player.global_position

	# A fast flick that leaves the bag at its top is neither a floor drop nor a use.
	var frame: Control = hud.original_inventory_gesture_bounds() if hud.original_inventory_is_open() else hud.lineage_inventory_ui.inventory_panel
	var above := Vector2(start.x,maxf(2.0,(frame.get_global_transform_with_canvas()*Vector2.ZERO).y-24.0))
	touch(start,true)
	drag(start-Vector2(0,35),Vector2(0,-35))
	drag(above,above-start+Vector2(0,35))
	touch(above,false)
	await frames()
	check(held() == count and used.is_empty() and not hud.original_drop_confirm_is_open() and world.player.click_path.is_empty(), "a flick past the bag's edge neither drops nor uses an item nor walks")
	start = await visible_bag_point(world,hud,item)

	for cause: String in ["focus loss","resize","Escape","closing the bag"]:
		start = await visible_bag_point(world,hud,item)
		await lift(start,Vector2(-60,-10))
		check(str(hud.pointer_transfer.mode) == "drag" and hud.pointer_transfer.preview.visible, cause+": the item is lifted first")
		match cause:
			"focus loss": root.focus_exited.emit()
			"resize": root.size_changed.emit()
			"Escape":
				var escape := InputEventKey.new()
				escape.keycode = KEY_ESCAPE; escape.pressed = true
				root.push_input(escape,true)
			"closing the bag": hud.toggle_inventory()
		await frames(2)
		if cause != "closing the bag": check(idle() and bag_open(), cause+" ends the drag and keeps the bag open")
		touch(slot_point(0),false)
		await frames(4)
		check(idle() and world.quickslots == empty and held() == count, cause+": the release after it registers and drops nothing")
	if not bag_open():
		hud.toggle_inventory()
		await frames(30)
		start = await visible_bag_point(world,hud,item)

	# The right group turned to page five takes the item in slot 50 only.
	world._on_quickslot_edit_requested("page",1,4)
	await frames()
	await lift(start,Vector2(-60,-10))
	drag(slot_point(9),slot_point(9)-start)
	await process_frame
	touch(slot_point(9),false)
	await frames()
	check(hud.quickslot_index(9) == 49 and hud.quickslot_index(0) == 0 and str(world.quickslots[49].get("id","")).get_slice("@@@",0) == item, "the right page five takes the item, the left page stays: "+JSON.stringify(world.quickslots[49]))
	check(world.quickslots.slice(0,49) == empty.slice(0,49) and held() == count, "no other slot changed and nothing was used")
	var valid: Dictionary = world.quickslots[49].duplicate(true)
	world._on_quickslot_assignment_requested(49,"item","가방에 없는 물건")
	check(world.quickslots[49] == valid, "an item that is not in the bag cannot replace a binding")
	world._on_quickslot_assignment_requested(49,"skill","removed-test-skill")
	check(world.quickslots[49] == valid, "a removed skill cannot replace a binding")
	check(world.player.global_position == at and world.player.click_path.is_empty(), "no drag moved the character")
	hud.toggle_inventory()
	await frames(10)

func slot_drags() -> void:
	clear_slots()
	var count: int = held()
	world._on_quickslot_assignment_requested(0,"item",item)
	world._on_quickslot_edit_requested("auto_on",0,-1)
	await frames()
	var bound: Dictionary = world.quickslots[0].duplicate(true)
	if not check(bool(bound.get("auto",false)), "the slot starts on AUTO"): return
	await gesture(slot_point(0),slot_point(1),L.TOUCH_HOLD_SECONDS+0.2)
	check(world.quickslots[0].is_empty() and world.quickslots[1] == bound, "moving to an empty slot keeps the binding and its AUTO together")
	var field: Vector2 = root.get_visible_rect().size*Vector2(0.5,0.45)
	await gesture(slot_point(1),field,L.TOUCH_HOLD_SECONDS+0.2)
	check(world.quickslots[1] == bound and held() == count and world.player.click_path.is_empty(), "letting a slot go over the field keeps it, drops nothing and does not walk")
	await lift(slot_point(1),Vector2(-20,-60))
	var bin: Control = hud.pointer_transfer.remove_target
	if check(bin.visible, "lifting a slot shows the remove target"):
		var to: Vector2 = center(bin)
		drag(to,to-slot_point(1))
		await process_frame
		touch(to,false)
		await frames()
		check(world.quickslots[1].is_empty() and held() == count, "the remove target clears the binding only, not the item")
	else: touch(slot_point(1),false)

	# Android sends an emulated mouse click after a touch: it must not use the item.
	world._on_quickslot_assignment_requested(0,"item",item)
	await frames()
	world.hp = maxi(1,world._effective_max_hp()/4)
	world.item_use_cooldowns.clear()
	var pressed: Array = []
	var listen := func(index: int) -> void: pressed.append(index)
	hud.quickslot_pressed.connect(listen)
	touch(slot_point(0),true)
	await process_frame
	touch(slot_point(0),false)
	for down: bool in [true,false]:
		var click := InputEventMouseButton.new()
		click.device = InputEvent.DEVICE_ID_EMULATION
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = slot_point(0)
		click.pressed = down
		root.push_input(click,true)
	await frames()
	hud.quickslot_pressed.disconnect(listen)
	check(pressed == [0] and held() == count-1, "one touch with its emulated click uses one item: %s, %d of %d left" % [pressed,held(),count])

func layouts() -> void:
	clear_slots()
	for index: int in [0,7,23,49]: world._on_quickslot_assignment_requested(index,"item",item)
	world._on_quickslot_edit_requested("page",0,2)
	world._on_quickslot_edit_requested("page",1,4)
	var bindings: Array = world.quickslots.duplicate(true)
	check(world._save_game(true) == OK, "the layout saves")
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.ui_preferences.quickslot_pages.clear()
	world._load_game(true)
	check(JSON.stringify(world.quickslots) == JSON.stringify(bindings) and world._quickslot_pages() == [2,4], "all fifty slots and both pages survive save and load: "+str(world._quickslot_pages()))
	var job: String = world.job_class
	bindings = world.quickslots.duplicate(true)
	world._on_job_class_selected("요정")
	var changed: bool = world.job_class == "요정"
	evidence["class_change"] = changed
	if changed:
		world._on_quickslot_edit_requested("page",0,3)
		world._on_job_class_selected(job)
	check(world.job_class == job and world.quickslots == bindings and world._quickslot_pages() == [2,4], "another class (or its refusal) leaves this class's layout")
	clear_slots()
	check(world._save_game(true) == OK, "the empty layout saves")
	world._load_game(true)
	world._ensure_quickslots_seeded()
	check(world.quickslots.size() == 50 and world.quickslots.all(func(entry: Dictionary) -> bool: return entry.is_empty()), "a layout the player emptied is not filled again")

func skill_cooldown() -> void:
	var skill: Dictionary = {}
	for record: Dictionary in world._job_skills():
		if world._quickslot_registration_error("skill",str(record.get("id",record.name))).is_empty():
			skill = record
			break
	if skill.is_empty():
		evidence["skill_cooldown"] = "no registrable skill"
		return
	clear_slots()
	for index: int in [0,1]: world._on_quickslot_assignment_requested(index,"skill",str(skill.get("id",skill.name)))
	world.skill_cooldowns[str(skill.name)] = 8.0
	hud.refresh_clock = 0
	hud._process(.2)
	var labels: Array = hud.quickslot_cooldown_labels
	check(not str(labels[0].text).is_empty() and labels[0].text == labels[1].text and str(labels[2].text).is_empty(), "the same skill in two slots shows one cooldown: %s / %s" % [labels[0].text,labels[1].text])
	world.skill_cooldowns.erase(str(skill.name))

func locks() -> void:
	world._set_item_locked(item,true)
	var count: int = held()
	world.hp = maxi(1,world._effective_max_hp()/4)
	world.item_use_cooldowns.clear()
	world._use_quickslot_item(item)
	check(held() == count and str(hud.message_label.text) == "잠긴 아이템입니다", "a locked item is kept and the slot says why (%d -> %d, %s)" % [count,held(),hud.message_label.text])
	world._set_item_locked(item,false)
	world._use_quickslot_item(item)
	check(held() == count-1, "unlocked, the same slot uses one (%d -> %d)" % [count,held()])

## Needs the original definitions: original gear 702 and 632, scroll 6401.
func worn_slots() -> void:
	if not PRESENCE.definitions(): return
	var request: Array = []
	for id: int in [SWORD,EARRING,WEAPON_SCROLL]:
		world.catalog_db["아이템"].append(world.source_item_definition(id).get("native_record",{}))
		request.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	world._index_catalog_item_sources()
	world.level = 80
	if not check(SUPPLY.commit(world,request,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "original gear"): return
	var refs: Dictionary = {}
	for uid: String in world.item_instances:
		refs[int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))] = str(world.item_instances[uid].name)+"@@@"+uid
	var worn: Dictionary = world.equipped_items.duplicate(true)
	world._equip_reference_in_slot(refs[SWORD],"helmet")
	check(world.equipped_items == worn, "a weapon is refused on the helmet slot without any change")
	world._equip_reference_in_slot(refs[EARRING],"earring2")
	check(str(world.equipped_items.get("earring2",{}).get("instance_id","")) == str(refs[EARRING]).get_slice("@@@",1), "an earring goes to the second earring slot the player chose (%s)" % hud.message_label.text)
	world._set_item_locked(refs[SWORD],true)
	var scroll: String = str(refs[WEAPON_SCROLL]).get_slice("@@@",0)
	var before: Array = [world.item_instances[str(refs[SWORD]).get_slice("@@@",1)].get("level"),world.inventory.get(scroll)]
	world._attempt_enhancement(scroll,refs[SWORD])
	check([world.item_instances[str(refs[SWORD]).get_slice("@@@",1)].get("level"),world.inventory.get(scroll)] == before and str(hud.message_label.text).contains("잠금"), "a locked weapon is refused by the scroll, which is kept")

func finish(target: Node) -> void:
	target.queue_free()
	await process_frame
	await process_frame
	restore_user("user://")
	print("UI_POINTER_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.get("bag") == "original", "the original bag and original gear")))
	quit(0 if failures.is_empty() else 1)
