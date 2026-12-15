extends "res://tests/quickslot_ui_paths523_main_test.gd"
## User 2026-12-07 (523.1279) "큇슬롯에 안올라가는게 많아" -> "각인장비상자류".
## The engraved equipment box family (각인 장비 상자, 상급/최상급/빛나는 각인
## 장비 상자, class boxes, "(각인)" boxes) on a phone screen, through the real
## controls only:
##  1. register: open the original bag, tap the box, its detail (magnifier),
##     퀵슬롯, then touch a bottom quick slot (the drag and the empty-slot
##     search are swept by quickslot_ui_paths523_main_test);
##  2. use: with the bag closed, touch that quick slot. It must do what the
##     bag's own use does: open the box (the stack goes down, or the original
##     selection / confirmation window opens), never a refusal.
## Every definition row whose name holds 각인 and 상자 is granted (--match=
## narrows it, --limit=N takes an even spread of N rows).
const BOX_PARTS := ["각인", "상자"]
const BOX_STACK = preload("res://scripts/loot/current523_native_stack.gd")
const BOX_USE = preload("res://scripts/loot/patch523_item_use.gd")
const BOX_QUANTITY = preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
var use_audit: Dictionary = {}
var granted_rows: Dictionary = {}
var bag_refuses: Dictionary = {}
var active_box_ref: String = ""

func box_stock_evidence(ref: String) -> Dictionary:
	var name: String = ref.get_slice("@@@", 0)
	var physical: Array = []
	for uid: String in w.item_instances:
		var entry: Dictionary = w.item_instances[uid]
		if entry.get("name") != name: continue
		var record: Dictionary = entry.get("record", {})
		var owned: Dictionary = BOX_STACK.proof(w, uid)
		physical.append({"uid":uid,"source_id":record.get("sourceId", ""),"item_class_id":record.get("source_item_class_id", 0),
			"bless":record.get("source_bless_raw", 1),"remaining":owned.get("remaining", -1),"proof_ok":not owned.is_empty(),
			"receipt":entry.get(BOX_STACK.RECEIPT, {}).duplicate(true)})
	return {"count":int(w.inventory.get(name, 0)),"physical":physical}

func original_count(state: Dictionary, record: Dictionary) -> int:
	var total: int = 0
	for row: Dictionary in state.physical:
		if row.proof_ok and row.item_class_id == record.get("source_item_class_id", 0) and row.bless == record.get("source_bless_raw", 1): total += int(row.remaining)
	return total

func box_quantity_state() -> Dictionary:
	var controller: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(controller) or not controller.drop_confirm_is_open(): return {"open":false}
	var popup: RefCounted = controller.drop_confirm_popup()
	return {"open":true,"stage":popup.stage,"operation":popup.get("_operation"),"count":popup.count(),"maximum":popup.get("_maximum")}

func close_windows() -> void:
	var quantity: Dictionary = box_quantity_state()
	if quantity.open:
		var before: int = stock(active_box_ref)
		hud.original_main_ui_controller.close_drop_confirm()
		(evidence.get_or_add("quantity_cancellations", []) as Array).append({"ref":active_box_ref,"before":quantity,"after":box_quantity_state(),"stock_before":before,"stock_after":stock(active_box_ref)})
	await super.close_windows()

func box_rows() -> Array:
	var parts: Array = BOX_PARTS
	for arg: String in args():
		if arg.begins_with("--match="): parts = Array(arg.trim_prefix("--match=").split(",", false))
	var rows: Array = []
	# No original pack (CI): the test fixture's engraved box
	# (tests/support/original_item_fixture.gd).
	if not native: ITEM_FIXTURE.install(w, ["box"])
	for raw: Variant in w.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var row: Dictionary = raw
		var name: String = str(row.get("name", ""))
		if parts.any(func(part: String) -> bool: return not name.contains(part)): continue
		if Retired.record(row) or Retired.retired_reference(name) or not Dummy.reason(row).is_empty(): continue
		rows.append(row)
	return rows

func grant_boxes() -> Array:
	var names: Dictionary = {}
	# An even spread of --limit=N definitions (default 60: a bag of every
	# engraved box row is far over the weight limit, which refuses use).
	var rows: Array = box_rows()
	# Without the original pack (CI) the boxes are the TWILIGHT catalogue
	# rows and have no original bag rule: 12 rows, registration only.
	var limit: int = 60 if native else 12
	for arg: String in args():
		if arg.begins_with("--limit="): limit = int(arg.trim_prefix("--limit="))
	if limit > 0 and rows.size() > limit:
		var spread: Array = []
		for i: int in limit: spread.append(rows[int(float(i) * rows.size() / limit)])
		rows = spread
	evidence["box_definitions_requested"] = rows.size()
	evidence["box_definitions_granted"] = 0
	for row: Dictionary in rows:
		if not grant_row(row, 3): continue
		evidence["box_definitions_granted"] += 1
		names[str(row.get("name", ""))] = true
		granted_rows[str(row.get("name", ""))] = row
	w._update_hud(); hud.refresh_inventory(w.inventory)
	await frames(4)
	var refs: Array = []
	for entry: Dictionary in bag._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if names.has(ref.get_slice("@@@", 0)) and held(ref): refs.append(ref)
	evidence["box_definitions"] = box_rows().size()
	evidence["box_names"] = names.size()
	return refs

func grant_row(row: Dictionary, amount: int) -> bool:
	var name: String = str(row.get("name", ""))
	var before: Dictionary = box_stock_evidence(name)
	var source_id: String = str(row.get("sourceId", ""))
	hud.message_label.text = ""
	if not source_id.is_empty(): w._grant_playtest_catalog_variant(source_id, amount)
	else: w._grant_playtest_catalog_item(name, amount)
	var after: Dictionary = box_stock_evidence(name)
	(evidence.get_or_add("grants", []) as Array).append({"name":name,"source_id":source_id,"item_class_id":row.get("source_item_class_id", 0),"requested":amount,"before":before,"after":after,"message":str(hud.message_label.text)})
	if native or row.get("source_m_native_item", false):
		# A failed real supply is a failed case, never an invented name balance.
		var exact: bool = int(after.count) - int(before.count) == amount
		if row.get("source_m_native_item", false): exact = exact and original_count(after, row) - original_count(before, row) == amount
		return check(exact, "original box supplied exactly %d with its identity: %s (%s)" % [amount, name, hud.message_label.text])
	if int(after.count) <= int(before.count):
		# The no-pack fixture declares no original item or physical receipt.
		w.inventory[name] = int(before.count) + amount
		w.mark_ownership_changed()
	return true

func stock(ref: String) -> int:
	return int(w.inventory.get(ref.get_slice("@@@", 0), 0))

func prepared_box(ref: String) -> String:
	active_box_ref = ref
	var old_job: String = w.job_class
	var record: Dictionary = granted_rows.get(ref.get_slice("@@@", 0), {})
	var classes: Array = FIELDS.field(record, "source_class_names", [])
	if native and not classes.is_empty(): w.job_class = str(classes[0])
	var details: Dictionary = {"source_id":record.get("sourceId", ""),"item_class_id":record.get("source_item_class_id", 0),"classes":classes,
		"unresolved_classes":FIELDS.field(record, "source_unresolved_class_ids", []),"job_before":old_job,"job_for_use":w.job_class,
		"before":box_stock_evidence(ref),"popup_before":box_quantity_state()}
	var reason: String = ""
	if native:
		details["class_id"] = BOX_STACK.current_class(w)
		details["eligibility"] = BOX_USE.eligibility(w, record)
		if not details.unresolved_classes.is_empty() or (not classes.is_empty() and int(details.class_id) <= 0): reason = "fixture: original usable class unresolved"
	if reason.is_empty(): reason = await via_detail(ref)
	if reason.is_empty() and native: reason = await via_tap(ref)
	details["after"] = box_stock_evidence(ref)
	details["popup_after"] = box_quantity_state()
	await close_windows()
	w.job_class = old_job
	details["job_restored"] = w.job_class
	(evidence.get_or_add("cases", {}) as Dictionary)[ref] = details
	active_box_ref = ""
	return reason

## Complete the bag's quantity step before comparing its actual use answer.
func bag_use(ref: String) -> String:
	await close_windows()
	if not await open_bag(): return "bag does not open"
	var at: Vector2 = await reveal(ref)
	if not at.is_finite(): return "bag slot not reachable"
	var details: Dictionary = {"before":box_stock_evidence(ref),"popup_before":box_quantity_state()}
	hud.message_label.text = ""
	await tap(at); await frames(2); await tap(at); await frames(6)
	var quantity: Dictionary = box_quantity_state()
	details["popup_after_bag_use"] = quantity
	var problem: String = ""
	if quantity.open:
		if quantity.operation != "quantity" or quantity.stage != "keypad" or quantity.count != 1:
			problem = "bag: unexpected quantity operation or count"
		else:
			var popup: RefCounted = hud.original_main_ui_controller.drop_confirm_popup()
			var located: Dictionary = BOX_QUANTITY.NamedTree.locate(popup._scene, popup._out, "Btn_Select")
			var node: Variant = located.player.source_nodes.get(located.offset) if located.get("ok", false) else null
			var button: Control = node.get_meta("source_button")._input_area if is_instance_valid(node) and node.has_meta("source_button") else null
			if not is_instance_valid(button) or off_screen(center(button)):
				problem = "bag: original quantity confirmation button unavailable"
			else:
				await tap(center(button)); await frames(6)
				details["accepted_quantity"] = 1
				if box_quantity_state().open: problem = "bag: quantity confirmation stayed open"
	var answer: String = str(hud.message_label.text) if problem.is_empty() else problem
	details["after"] = box_stock_evidence(ref)
	details["popup_after_confirmation"] = box_quantity_state()
	details["message"] = str(hud.message_label.text)
	details["problem"] = problem
	(evidence.get_or_add("bag_answers", {}) as Dictionary)[ref] = details
	await close_windows(); await close_bag()
	return answer

## Touch the registered quick slot with the bag closed; "" when the box
## opened (stack spent, or a selection / confirmation window took over).
func via_tap(ref: String) -> String:
	await close_bag()
	w.item_use_cooldowns = {}
	hud.message_label.text = ""
	var before: int = stock(ref)
	var entry: Variant = w.quickslots[slot_index()]
	if not entry is Dictionary or (entry as Dictionary).is_empty(): return "tap: slot empty before the touch"
	var quick: Control = quick_control()
	if not is_instance_valid(quick) or not quick.is_visible_in_tree(): return "tap: quick slot hidden"
	await tap(center(quick))
	await frames(6)
	var message: String = str(hud.message_label.text)
	var opened: String = ""
	if stock(ref) < before: opened = "spent"
	elif hud.reward_choice_blocks_pointer(): opened = "selection window"
	elif hud._source_modal_owns_pointer() or feature_window_open(): opened = "original window"
	elif popup_open(): opened = "choice dialog"
	elif hud.get_node("Root").get_children().any(func(n: Node) -> bool: return n.name == "TwilightConfirmation" and not n.is_queued_for_deletion()): opened = "confirmation"
	elif hud.workspace != null and hud.workspace.visible: opened = "window " + str(hud.active_section)
	elif is_instance_valid(w.get_node_or_null("Source523CashSelect")): opened = "selection window"
	use_audit[ref] = [opened, message]
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation": dialog.queue_free()
	if hud._source_modal_owns_pointer() and hud.original_main_ui_controller.has_method("close_modal_windows"): hud.original_main_ui_controller.close_modal_windows()
	await close_windows()
	if opened.is_empty():
		# The same box used from the open bag (tap, then tap again while its
		# 사용 marker shows). A refusal the bag gives as well is the item's
		# own rule, not a quick slot problem; it is listed, not failed.
		var bag_answer: String = await bag_use(ref)
		if bag_answer == message and not message.is_empty():
			bag_refuses[ref.get_slice("@@@", 0)] = message
			return ""
		return "tap: nothing opened (%s; the bag: %s)" % [message, bag_answer]
	return ""


func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2408, 1080)
	for arg: String in args():
		if arg.begins_with("--size="): root.size = Vector2i(int(arg.trim_prefix("--size=").get_slice("x", 0)), int(arg.trim_prefix("--size=").get_slice("x", 1)))
	evidence["screen"] = [root.size.x, root.size.y, VISIBLE]
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if check(QA.enter_game(w, "기사"), "actual Main map entry"):
		hud = w.hud; bag = hud.lineage_inventory_ui
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		w.level = 85
		# Room for every box and what they hold: a bag over the weight limit
		# refuses every use (무거워서 사용할 수 없습니다), not what this audits.
		w.con_stat = 100000
		await frames(20)
		native = hud.has_method("requires_original_inventory_ui") and hud.requires_original_inventory_ui() and is_instance_valid(hud.get("original_main_ui_controller"))
		evidence["use_checked"] = native
		var refs: Array = await grant_boxes()
		evidence["box_rows"] = refs.size()
		if check(refs.size() >= 1, "engraved boxes in the bag (%d rows)" % refs.size()):
			var counts: Dictionary = {}
			for ref: String in refs:
				if not held(ref): continue
				var reason: String = await prepared_box(ref)
				var key: String = "ok" if reason.is_empty() else reason.get_slice(" (", 0)
				print("QUICKSLOT_ENGRAVED_BOX_ITEM ", JSON.stringify([ref.get_slice("@@@", 0), reason, use_audit.get(ref, [])]))
				counts[key] = int(counts.get(key, 0)) + 1
				if not reason.is_empty():
					print("QUICKSLOT_ENGRAVED_BOX_REFUSED ", JSON.stringify([ref.get_slice("@@@", 0), reason]))
					check(false, "%s: %s" % [ref.get_slice("@@@", 0), reason])
			evidence["counts"] = counts
			var how: Dictionary = {}
			for ref: String in use_audit: how[str(use_audit[ref][0])] = int(how.get(str(use_audit[ref][0]), 0)) + 1
			evidence["opened_by"] = how
			evidence["no_original_picture_in_bag_either"] = no_picture
			evidence["bag_refuses_too"] = bag_refuses
			# Every bottom quick slot (both groups) takes a box from the open
			# bag (drag) and from its detail (퀵슬롯 then the slot).
			var first: String = ""
			for ref: String in refs:
				if held(ref): first = ref; break
			var slots: Dictionary = {}
			var shown: int = VISIBLE
			for visible: int in hud.v20_quickslot_buttons.size():
				VISIBLE = visible
				for path: String in ["drag", "detail"]:
					if first.is_empty() or not held(first): break
					var reason: String
					if path == "drag": reason = await via_drag(first)
					else: reason = await via_detail(first)
					slots["%d:%s" % [visible, path]] = reason
					check(reason.is_empty(), "visible quick slot %d via %s: %s" % [visible, path, reason])
			VISIBLE = shown
			evidence["every_slot"] = slots
		await close_bag()
		await clear_slot()
	if is_instance_valid(w): w.queue_free()
	await frames(4)
	restore_user("user://")
	print("QUICKSLOT_ENGRAVED_BOX_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, native, "engraved boxes registered and used through the original bag")))
	quit(0 if failures.is_empty() else 1)
