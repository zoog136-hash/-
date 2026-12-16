extends SceneTree
## Quick slot = bag (user 2026-12-02 "모든 아이템 퀵슬롯에 올리게 하고 사용 가능").
## Whatever the bag's second touch offers (사용/장착/해제) can be put on a quick
## slot, and a quick-slot touch reaches the same owner as that second touch, so
## the result (use, equip/unequip, window) or the refusal text is the bag's own.
## Real UI only: catalog test grant button -> original bag touch twice -> hold,
## drag onto the original quick slot -> touch the quick slot. Old registration
## refused items the bag still answers (e.g. "해당 아이템을 사용할 수 없습니다");
## these now register and say the same thing from the quick slot.
## Without the pinned 523 tables only the rules run. user:// is restored.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const LAYOUT = preload("res://scripts/ui/reference_layout.gd")
const QUANTITY = preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
## [id, note, bag/quick expectation: consume | equip | same_message]
const CASES = [
	[233, "체력 회복제 (각인)", "consume"],
	[859, "전투 강화의 주문서 (각인)", "consume"],
	# #371161 지배석 특별 제작 상자 was removed by the user decision of
	# 2026-12-08 (removed_items523, deleted event item: no catalog row, no
	# grant). The same kind of 지배석 box that stays in the game:
	[323843, "일반 지배석 상자 (각인)", "consume"],
	[27, "일본도 (각인)", "equip"],
	[2972, "마법 주문서 (디텍션) - 가방도 사용 불가", "same_message"],
	[1185, "태고의 옥새 - 가방도 사용 불가", "same_message"],
	[19483, "변신 주문서 변형 - 가방도 사용 불가", "same_message"],
]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var bag: Control
var base: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_BAG_PARITY_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 4) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var registration: String = world.split("func _quickslot_registration_error(",false,1)[1].get_slice("\nfunc ",0)
	check(registration.contains("QUICK_ITEM_BINDING.count(selected,inventory,item_instances)") and not registration.contains("_quickslot_item_supported"), "registration checks ownership independently of the use action")
	check(world.contains('return action if action in ["사용","장착","해제"] else ""'), "only the bag's use/equip/unequip actions count (not the solvent target mode)")
	check(world.contains("\t\t_activate_inventory_input(reference)") and world.contains("\t\t_unequip_item_reference(reference)"), "a quick-slot press reaches the bag's own use/unequip owners")
	var inventory: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_inventory.gd")
	check(inventory.contains("func item_action_kind(reference: String) -> String:"), "the bag exposes its action kind")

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

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func close_popups() -> void:
	var controller: Variant = hud.get("original_main_ui_controller")
	if is_instance_valid(controller): controller.close_drop_confirm()
	hud.set("card_reveal_stage", null)
	for child: Node in hud.get_children():
		if str(child.name).begins_with("CardRevealLayer") or str(child.name).begins_with("EnhancementRevealLayer"):
			hud.remove_child(child); child.free()
	if hud.has_meta("patch523_reward_choice"):
		var choice: Variant = hud.get_meta("patch523_reward_choice")
		if is_instance_valid(choice): choice.queue_free()
		hud.remove_meta("patch523_reward_choice")
	for popup: Node in root.find_children("*", "AcceptDialog", true, false):
		if (popup as Window).visible: (popup as Window).hide(); popup.queue_free()
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()

func open_bag() -> bool:
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	close_popups()
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace != null and hud.workspace.visible and hud.has_method("_close_workspace"): hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func reset() -> void:
	close_popups()
	# Ledgers that name the removed physical stacks go back with them.
	w.consumable_service.import_state(base.consumable.duplicate(true))
	w.card_draw_fusion.import_state(base.cards.duplicate(true))
	w.growth.state = base.growth.duplicate(true)
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}; w.active_item_buffs = {}
	for slot: String in w.equipped_items.keys(): w.equipped_items.erase(slot)
	w.patch523_owner_state_problem = ""; w.quest_service.save_blocked = false
	w.hp = maxi(1, w._effective_max_hp() / 2); w.mp = maxi(1, w._effective_max_mp() / 2)
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	# Keep the deliberately cleared slots empty when the isolated save is read.
	w.ui_preferences.edited_quickslots[w.job_class] = true
	hud.message_label.text = ""
	w._update_hud(); hud.refresh_inventory(w.inventory)

func state() -> Dictionary:
	var equipped: Dictionary = {}
	for slot: String in w.equipped_items.keys(): equipped[slot] = str((w.equipped_items[slot] as Dictionary).get("instance_id", ""))
	var path: String = w.save_path()
	if w.background_save_pending(): w._finish_background_save(true)
	return {"inv":w.inventory.duplicate(true),"hp":w.hp,"mp":w.mp,"buffs":w.active_item_buffs.keys(),"equipped":equipped,
		"active":str(hud.active_section),"reveal":hud.is_card_reveal_busy(),"save":FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""}

## Accept a confirmation, a stat/target choice or claim the first original reward.
func accept(log: Array) -> void:
	for round: int in 3:
		var found: bool = false
		# Several copies of an original box now open Common_Calculator.
		# Accept one through its real button before inspecting the debit or
		# starting the next drag; an open keypad correctly blocks both.
		var controller: Variant = hud.get("original_main_ui_controller")
		var quantity: Variant = controller.drop_confirm_popup() if is_instance_valid(controller) else null
		if quantity != null and quantity.is_open():
			if not check(quantity._operation == "quantity" and quantity.stage == "keypad" and quantity.count() == 1, "bag/quick parity offers exactly one box, not a ground drop"): return
			var located: Dictionary = QUANTITY.NamedTree.locate(quantity._scene, quantity._out, "Btn_Select")
			var node: Variant = located.player.source_nodes.get(located.offset) if located.get("ok", false) else null
			var button: Control = node.get_meta("source_button")._input_area if is_instance_valid(node) and node.has_meta("source_button") else null
			if not check(is_instance_valid(button), "the original quantity confirmation button is bound"): return
			log.append("quantity:1")
			await tap(button.get_global_transform_with_canvas() * (button.size * 0.5))
			continue
		for dialog: Node in hud.get_node("Root").get_children():
			if dialog.name == "TwilightConfirmation" and not dialog.is_queued_for_deletion() and dialog.has_method("_accept"):
				log.append("confirm"); dialog.call("_accept"); found = true; break
		for popup: Node in root.find_children("*", "AcceptDialog", true, false):
			var dialog_window: AcceptDialog = popup as AcceptDialog
			if dialog_window.visible and not dialog_window.is_queued_for_deletion():
				log.append("choice"); dialog_window.confirmed.emit(); dialog_window.hide(); found = true; break
		if not found: break
		await frames(2)
	var choice: Variant = hud.get_meta("patch523_reward_choice") if hud.has_meta("patch523_reward_choice") else null
	if is_instance_valid(choice) and choice.has_method("original_rows"):
		var rows: Array = choice.call("original_rows")
		log.append("select:%d" % rows.size())
		if not rows.is_empty(): log.append("claim:" + str(choice.call("claim_entity", int(rows[0].entity_id))))

func reference(name: String) -> String:
	for entry: Dictionary in bag._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name and not (ref.contains("@@@") and w._is_instance_equipped(ref.get_slice("@@@", 1))): return ref
	return ""

func slot_point(ref: String) -> Vector2:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in 40:
		if view._hits.has(ref):
			var control: Control = view._hits[ref].control
			var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
			if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0, -60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

func marker(ref: String) -> String:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	if not view._hits.has(ref): return "<no slot>"
	var node: Variant = view._hits[ref].native_slot_scene.get("source_nodes").get(SLOTS.ACTION)
	if not is_instance_valid(node) or not (node as Node2D).is_visible_in_tree(): return ""
	return str(node.get_meta("source_text").original_options.get("text", "")) if node.has_meta("source_text") else ""

func outcome(name: String, before: Dictionary, after: Dictionary, message: String) -> Dictionary:
	var used: int = int(before.inv.get(name, 0)) - int(after.inv.get(name, 0))
	var gained: bool = false
	for key: Variant in after.inv:
		if key != name and int(after.inv[key]) > int(before.inv.get(key, 0)): gained = true
	var effect: bool = gained or after.hp != before.hp or after.mp != before.mp or after.buffs != before.buffs or after.save != before.save or after.reveal
	return {"used":used,"effect":effect,"equipped":after.equipped != before.equipped,"window":after.active != before.active or after.reveal,"message":message.left(80)}

func meets(result: Dictionary, expected: String) -> bool:
	match expected:
		"consume": return result.used == 1 and result.effect
		"equip": return result.equipped
		"window": return result.window or (result.used == 1 and result.effect)
	return expected.begins_with("msg:") and result.message == expected.trim_prefix("msg:") and result.used == 0

func use_from_bag(name: String) -> Dictionary:
	if not await open_bag(): return {"error":"bag"}
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	var at: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	if not at.is_finite(): return {"error":"slot"}
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: Dictionary = state()
	await tap(at)
	var shown: String = marker(ref)
	if shown.is_empty(): return {"error":"no marker","marker":shown}
	await tap(at)
	var message: String = str(hud.message_label.text)
	var log: Array = []
	await frames(3); await accept(log); await frames(3)
	var result: Dictionary = outcome(name, before, state(), message)
	result["marker"] = shown; result["dialogs"] = log
	return result

func use_from_quick(name: String) -> Dictionary:
	close_popups()
	var ref: String = reference(name)
	if ref.is_empty(): return {"error":"no unit"}
	var reason: String = w._quickslot_registration_error("item", ref)
	if not reason.is_empty(): return {"error":reason}
	hud._emit_quickslot_assignment(0, "item", ref)
	await frames(2)
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: Dictionary = state()
	hud.quickslot_pressed.emit(0)
	var message: String = str(hud.message_label.text)
	var log: Array = []
	await frames(3); await accept(log); await frames(3)
	return outcome(name, before, state(), message)

func grant_button(id: int, presses: int) -> String:
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(id))
	if record.is_empty(): return ""
	hud.catalog_category = "아이템"; hud.selected_catalog_record = record
	# The button's own handler (the button exists once the catalog panel is built).
	var button: Variant = hud.get("playtest_grant_button")
	for press: int in presses:
		if is_instance_valid(button): (button as Button).pressed.emit()
		else: hud._request_playtest_catalog_grant()
	w._update_hud(); hud.refresh_inventory(w.inventory)
	return str(record.name)


func _swipe(from: Vector2, to: Vector2, hold: bool) -> void:
	touch(from, true)
	if hold: await create_timer(LAYOUT.TOUCH_HOLD_SECONDS + 0.2).timeout
	else: await process_frame
	for step: int in range(1, 9):
		var event := InputEventScreenDrag.new()
		event.index = 0; event.position = from.lerp(to, float(step) / 8.0); event.relative = (to - from) / 8.0
		root.push_input(event, true)
		await process_frame
	touch(to, false)
	await frames(8)

func any_reference(name: String) -> String:
	for entry: Dictionary in bag._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name: return ref
	return ""

func drag_to_quick(name: String, visible: int) -> Dictionary:
	if not await open_bag(): return {"error":"bag"}
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	if ref.is_empty(): ref = any_reference(name)
	var from: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	var quick: Control = hud.original_quickslot_control(visible)
	if not from.is_finite() or not is_instance_valid(quick): return {"error":"controls"}
	var slot: int = hud.quickslot_index(visible)
	w.quickslots[slot] = {}
	hud.message_label.text = ""
	var source: Dictionary = hud.pointer_transfer._source_at(from)
	var before: Dictionary = {"from":source.get("from", ""),"reference":source.get("id", ""),"quantity_open":hud.original_drop_confirm_is_open(),"target":hud.pointer_transfer._quickslot_target(quick.get_global_transform_with_canvas() * (quick.size * 0.5))}
	await _swipe(from, quick.get_global_transform_with_canvas() * (quick.size * 0.5), true)
	var entry: Variant = w.quickslots[slot]
	return {"ok":entry is Dictionary and not (entry as Dictionary).is_empty(),"slot":slot,"reference":ref,"message":str(hud.message_label.text),"before":before,"assigned":entry.duplicate(true) if entry is Dictionary else entry}

func quick_touch(name: String, visible: int) -> Dictionary:
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(4)
	var quick: Control = hud.original_quickslot_control(visible)
	if not is_instance_valid(quick): return {"error":"quick"}
	var at: Vector2 = quick.get_global_transform_with_canvas() * (quick.size * 0.5)
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: Dictionary = state()
	await tap(at)
	var message: String = str(hud.message_label.text)
	var log: Array = []
	await frames(3); await accept(log); await frames(3)
	var result: Dictionary = outcome(name, before, state(), message)
	result["dialogs"] = log
	return result

func parity(id: int, expected: String) -> void:
	reset()
	var equip: bool = expected == "equip"
	var name: String = grant_button(id, 1 if equip else 3)
	if not check(not name.is_empty() and int(w.inventory.get(name, 0)) >= 1, "#%d test grant reaches the bag" % id): return
	var bag_result: Dictionary = await use_from_bag(name)
	close_popups()
	if hud.workspace != null and hud.workspace.visible and hud.has_method("_close_workspace"): hud._close_workspace()
	var registered: Dictionary = await drag_to_quick(name, 6)
	evidence[str(id)] = {"bag":bag_result,"registration":registered}
	if not check(registered.get("ok", false), "#%d hold-drag registers it on the quick slot: %s" % [id, JSON.stringify(registered)]): return
	var quick_result: Dictionary = await quick_touch(name, 6)
	close_popups()
	var same: bool = false
	match expected:
		"consume": same = bag_result.get("used") == 1 and bag_result.get("effect", false) and quick_result.get("used") == 1 and quick_result.get("effect", false)
		# The bag equipped it; the quick slot holds that worn unit and takes it off (해제).
		"equip": same = bag_result.get("equipped", false) and quick_result.get("equipped", false) and w.equipped_items.is_empty()
		"same_message": same = not str(bag_result.get("message", "")).is_empty() and bag_result.get("message") == quick_result.get("message") \
			and bag_result.get("used") == 0 and quick_result.get("used") == 0
	evidence[str(id)]["quick"] = quick_result
	check(same, "#%d quick-slot touch = bag second touch (%s): bag %s quick %s" % [id, expected, JSON.stringify(bag_result), JSON.stringify(quick_result)])

func locked_and_reload() -> void:
	reset()
	var name: String = grant_button(2972, 2)
	if not await open_bag(): return
	var ref: String = reference(name)
	w._set_item_locked(ref, true)
	var registered: Dictionary = await drag_to_quick(name, 7)
	if not check(registered.get("ok", false), "locked ownership may still be displayed in a slot"): return
	var blocked: Dictionary = await quick_touch(name, 7)
	check(blocked.get("used") == 0 and str(blocked.get("message","")).contains("잠긴"), "locked item refuses a real quickslot tap")
	if not check(w._save_game(true) == OK, "slot saved"): return
	w._load_game(true)
	await frames(4)
	check(w._quickslot_item_reference(w.quickslots[registered.slot]) == ref and w._item_locked(name,ref.get_slice("@@@",1)), "the same locked unit and slot survive save/load")

func runtime() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return
	hud = w.hud; bag = hud.lineage_inventory_ui
	w.field_population.set_process(false); w.player.set_physics_process(false)
	w._clear_monsters(); w._clear_drops()
	w.level = 85; w.gold = 100000000
	base = {"consumable":w.consumable_service.export_state().duplicate(true),"cards":w.card_draw_fusion.export_state().duplicate(true),"growth":w.growth.state.duplicate(true)}
	await frames(20)
	if not check(is_instance_valid(hud.get("original_main_ui_controller")) and await open_bag(), "the original bag opens"): return
	for case: Array in CASES:
		await parity(int(case[0]), str(case[2]))
	await locked_and_reload()
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("QUICKSLOT_BAG_PARITY_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "quickslot/bag parity on actual Main")))
	quit(0 if failures.is_empty() else 1)
