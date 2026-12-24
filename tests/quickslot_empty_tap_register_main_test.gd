extends "res://tests/quickslot_register523_main_test.gd"
## A vacant quick slot takes the skill or item whose tapped name is on screen
## (original Tutorial_Scene_65: "아이템이나 스킬을 선택한 상태에서 비어있는 퀵
## 슬롯을 터치하면, 바로 사용할 수 있도록 퀵 슬롯 지정 됩니다."). Actual Main at
## the phone's 2000x897, by screen touch. Only while the skill window or the bag
## is open and shows the name: no window, a name that is gone, an unlearned
## skill, a filled slot, a detail and a second vacant slot register nothing.
## Without the pack the bag half runs on the TWILIGHT bag.
var world: Node
var hud: Node
var asked: Array = []

func run() -> void:
	snapshot_user("user://")
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	root.size = Vector2i(2000,897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -100000
	var pack_mode: bool = false
	if check(QA.enter_game(world,"기사"), "actual Main map entry"):
		hud = world.hud
		world._clear_monsters()
		await frames(30)
		for index: int in world.quickslots.size(): world.quickslots[index] = {}
		world.ui_preferences.edited_quickslots[world.job_class] = true
		world._publish_player_quickslot_hud()
		await frames(4)
		hud.quickslot_assignment_requested.connect(func(index: int,kind: String,id: String) -> void: asked.append([index,kind,id]))
		var ctl: Variant = hud.get("original_main_ui_controller")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and not PRESENCE.SOURCE.not_installed()
		if pack_mode: await _skill(ctl)
		await _bag()
		if pack_mode: await _covered(ctl)
		if pack_mode: await _reload()
	print("QUICKSLOT_EMPTY_TAP_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, pack_mode, "the original skill window")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

## Press and release in one frame: a held touch is another gesture.
func quick_tap(at: Vector2) -> void:
	touch(at,true); touch(at,false)
	await frames(3)

func _entry(visible: int) -> Dictionary: return world.quickslots[hud.quickslot_index(visible)]

func _skill(ctl: Object) -> void:
	var catalog: Object = world.original_skills.catalog
	hud.open_skills()
	await frames(8)
	var window: Object = ctl.skill_window()
	if not check(window != null and window.is_open(), "the original skill window"): return
	var ready: Array = []
	var raw: Vector2 = Vector2.INF
	for index: int in window._slots:
		var area: Variant = window._slots[index].get("area")
		if not area is Control or hud.original_skill_window_hit_at(center(area)).is_empty(): continue
		var id: String = str(window._slots[index].id)
		var record: Dictionary = catalog.record_for(id)
		if str(catalog.resolve(record).get("activation","")) == "active" and not record.has("equipment_spell523") and ready.size() < 2:
			catalog.learned[id] = 1
			if world._quickslot_registration_error("skill",id).is_empty(): ready.append([id,center(area)])
		elif raw == Vector2.INF and not world._quickslot_registration_error("skill",id).is_empty(): raw = center(area)
	if not check(ready.size() == 2 and raw.is_finite(), "two usable skills and one that cannot be registered in view"): return
	var first: Vector2 = center(slot_control(hud,1))
	var second: Vector2 = center(slot_control(hud,6))
	# Nothing tapped yet.
	await quick_tap(first)
	check(asked.is_empty() and _entry(1).is_empty(), "an open window without a name registers nothing")
	await quick_tap(ready[0][1])
	check(window.name_shown == ready[0][0], "the tapped skill shows its name")
	await quick_tap(first)
	check(asked == [[hud.quickslot_index(1),"skill",ready[0][0]]] and str(_entry(1).get("skill_id",_entry(1).get("id",""))) == ready[0][0] and not bool(_entry(1).get("auto",false)), "a vacant slot takes it, AUTO off: "+str(_entry(1)))
	check(window.is_open() and window.name_shown.is_empty() and not hud.workspace.visible, "the window stays, the name goes")
	await quick_tap(second)
	check(asked.size() == 1 and _entry(6).is_empty(), "the next vacant slot needs a new tap")
	# The other page half, and a slot that is already filled.
	await quick_tap(ready[1][1])
	var kept: Dictionary = _entry(1).duplicate(true)
	await quick_tap(first)
	check(asked.size() == 1 and _entry(1) == kept, "a filled slot is used, never replaced")
	await quick_tap(ready[1][1])
	if window.name_shown.is_empty(): await quick_tap(ready[1][1])
	await quick_tap(second)
	check(asked.size() == 2 and str(_entry(6).get("skill_id","")) == ready[1][0], "the right group works the same")
	world.quickslots[hud.quickslot_index(6)] = {}
	world._publish_player_quickslot_hud()
	await frames(4)
	await quick_tap(raw)
	await quick_tap(second)
	check(asked.size() == 2 and _entry(6).is_empty() and hud.message_label.text != "", "a skill that cannot be registered says why: "+hud.message_label.text)
	# The name is gone after its 3 s, or with the window.
	await quick_tap(ready[1][1])
	await create_timer(window.NAME_DURATION_SECONDS+0.3).timeout
	await quick_tap(second)
	check(asked.size() == 2 and _entry(6).is_empty(), "after the name is gone nothing registers")
	await quick_tap(ready[1][1])
	window.close()
	await frames(3)
	await quick_tap(second)
	check(asked.size() == 2 and _entry(6).is_empty(), "nor after the window is closed (a stray tap in a fight)")
	hud._close_workspace()
	await frames(3)
	evidence["skills"] = ready.map(func(row: Array) -> String: return str(world._skill_record(row[0]).name))

func _bag() -> void:
	var item: String = registrable_item(world)
	if not check(not item.is_empty(), "a registrable item"): return
	hud.toggle_inventory()
	await frames(30)
	var at: Vector2 = await visible_bag_point(world,hud,item)
	if not check(at.is_finite(), "the item in the open bag"): return
	var count: int = int(world.inventory.get(item,0))
	var before: int = asked.size()
	var to: Vector2 = center(slot_control(hud,2))
	await quick_tap(to)
	check(asked.size() == before and _entry(2).is_empty(), "an open bag without a name registers nothing")
	hud._close_workspace()
	if not hud.original_inventory_is_open() and not hud.lineage_inventory_ui.inventory_panel.is_visible_in_tree():
		hud.toggle_inventory()
		await frames(10)
	await quick_tap(at)
	check(hud.lineage_inventory_ui.item_name_is_shown(), "the tapped item shows its name")
	await quick_tap(to)
	check(asked.size() == before+1 and str(_entry(2).get("kind","")) == "item" and str(_entry(2).get("id","")) == item and int(world.inventory.get(item,0)) == count, "a vacant slot takes the item and none is used: "+str(_entry(2)))
	check(not hud.lineage_inventory_ui.item_name_is_shown(), "the name goes")
	await quick_tap(center(slot_control(hud,3)))
	check(asked.size() == before+1 and _entry(3).is_empty(), "one name, one slot")
	hud._close_workspace()
	await frames(3)
	if hud.original_inventory_is_open() or hud.lineage_inventory_ui.inventory_panel.is_visible_in_tree():
		await quick_tap(at)
		hud.toggle_inventory()
		await frames(10)
	await quick_tap(center(slot_control(hud,3)))
	check(asked.size() == before+1 and _entry(3).is_empty(), "with the bag closed nothing registers")
	hud._close_workspace()

## A full-screen original window hides the quick slots: its empty bottom takes
## the press. Before, 상점 / 작위 / 문양 used the potion or skill below it.
func _covered(ctl: Object) -> void:
	var vacant: Vector2 = center(slot_control(hud,3))
	var filled: Vector2 = center(slot_control(hud,2))
	var item: String = str(_entry(2).get("id",""))
	for key: String in ["trade","titles","emblems"]:
		if not check(bool(ctl.try_open_feature_window(key,[]).get("ok",false)), "the original window opens: "+key): continue
		await frames(6)
		var count: int = int(world.inventory.get(item,0))
		hud.message_label.text = ""
		await quick_tap(vacant)
		await quick_tap(filled)
		check(str(hud.message_label.text).is_empty() and not hud.workspace.visible and int(world.inventory.get(item,0)) == count and ctl.feature_window_is_open(key), "nothing below %s reacts: %s" % [key,hud.message_label.text])
		check(hud.blocks_world_input(root.get_visible_rect().get_center()), "the field below %s takes no press" % key)
		ctl.close_feature_windows("")
		await frames(4)
	# A window that opens while the finger is down takes the release too.
	var held: int = int(world.inventory.get(item,0))
	hud.message_label.text = ""
	touch(filled,true)
	await process_frame
	check(bool(ctl.try_open_feature_window("titles",[]).get("ok",false)), "a window opens over the held slot")
	touch(filled,false)
	await frames(4)
	check(str(hud.message_label.text).is_empty() and int(world.inventory.get(item,0)) == held, "the held slot below it is not used: "+hud.message_label.text)
	ctl.close_feature_windows("")
	await frames(4)
	hud.message_label.text = ""
	await quick_tap(vacant)
	check(hud.workspace.visible or not str(hud.message_label.text).is_empty(), "with the windows closed the slot answers again")
	hud._close_workspace()
	await frames(3)

func _reload() -> void:
	var kept: String = JSON.stringify([_entry(1).get("skill_id"),_entry(2).get("id")])
	check(world._save_game(true) == OK, "save")
	world.queue_free()
	await frames(4)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -100000
	check(QA.enter_game(world,"기사"), "Main again")
	hud = world.hud
	await frames(20)
	check(JSON.stringify([_entry(1).get("skill_id"),_entry(2).get("id")]) == kept, "both stay after a reload: "+kept)
