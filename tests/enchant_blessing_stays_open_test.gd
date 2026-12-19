extends "res://tests/enchant_direct_result_test.gd"
## 축복 부여 keeps the original enchant window open (user report: the enchant
## window closed after every 축복 부여 while 강화 kept it open, unlike the
## original). source_main_enchant_window._finish_blessing used to call
## _close_requested().
## Always (synthetic, no original files): after a confirmed 축복 부여 the
## window re-reads the scroll's remaining unblessed targets from
## consumable_service.bless_scroll_targets and stays open on them; it closes
## only when no target (or no scroll) is left.
## With the real 523 pack and original UI (--source523-pack): actual Main,
## the bag's 축복 부여 scroll opens the window, a real 강화 시작 touch and the
## confirmation commit a blessing, and the window is still open in its
## blessing mode with the blessed copy out of the list.
const BLESS_MARKER := "ENCHANT_BLESSING_STAYS_OPEN_RESULT"
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")

class Service extends Node:
	var views: Array = []
	var asked: Array = []
	func bless_scroll_targets(scroll_name: String, selected_uid: String = "") -> Dictionary:
		asked.append([scroll_name, selected_uid])
		return {"views": views.duplicate(true)}

class Holder extends Node:
	var consumable_service: Node

class Probe extends "res://scripts/ui/original_ui/source_main_enchant_window.gd":
	var updated: Array = []
	var closes: int = 0
	func is_open() -> bool: return true
	func update(scroll: String, candidates: Array, blessing: bool = false) -> Dictionary:
		updated.append([scroll, candidates.size(), blessing])
		return {"ok": true}
	func _close_requested() -> Dictionary:
		closes += 1
		return {"ok": true, "closed": true}

func _run() -> void:
	_synthetic()
	var pack: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = arg.trim_prefix("--source523-pack=")
	if not pack.is_empty():
		var saved: Dictionary = {}
		_snapshot("user://", saved)
		await _bless_main()
		_restore("user://", saved)
	print(BLESS_MARKER, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not pack.is_empty() and not str(evidence.get("bless_main", "")).ends_with("skipped"), "original enchant window 축복 부여 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _synthetic() -> void:
	var service := Service.new()
	var parent := Holder.new()
	parent.consumable_service = service
	parent.add_child(service)
	var hud := Node.new()
	parent.add_child(hud)
	root.add_child(parent)
	var window := Probe.new()
	window._hud = weakref(hud)
	window._blessing = true
	window._scroll = "축복 부여 주문서"
	window._scroll_row = {"reference": "축복 부여 주문서@@@77"}
	window._selected = "장갑@@@1"
	service.views = [{"target_id": "장갑@@@2"}, {"target_id": "투구@@@3"}]
	window._finish_blessing("축복 부여 주문서@@@77", "장갑@@@1")
	check(window.closes == 0, "a 축복 부여 with targets left does not close the window")
	check(window.updated == [["축복 부여 주문서", 2, true]], "the window stays in blessing mode on the remaining targets: %s" % str(window.updated))
	check(service.asked == [["축복 부여 주문서", "77"]], "the same physical scroll stack is re-read: %s" % str(service.asked))
	service.views = []
	window.updated.clear()
	window._finish_blessing("축복 부여 주문서@@@77", "장갑@@@1")
	check(window.closes == 1 and window.updated.is_empty(), "with no unblessed target left the window closes")
	window.closes = 0
	window._finish_blessing("다른 주문서", "장갑@@@1")
	check(window.closes == 0 and window.updated.is_empty(), "a stale confirmation for another scroll changes nothing")
	parent.queue_free()

func _bless_main() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await _frames(60)
	preload("res://tests/qa_class_selection.gd").enter_game(world)
	for i: int in range(600):
		await process_frame
		if world.current523_aden_source_active(): break
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	if not world.current523_aden_source_active() or not is_instance_valid(ctl) or not ctl.has_method("try_open_enchant_window"):
		evidence["bless_main"] = "original 523 map / original UI pack not installed: Main part skipped"
		world.queue_free()
		await _frames(3)
		return
	world.save_timer = -100000
	var record: Dictionary = world.patch523_equipment.record("2802").duplicate(true)
	if not check(not record.is_empty(), "original equipment 2802 (암령의 장갑)"):
		world.queue_free()
		return
	record["bless_state"] = "normal"
	if record.get("source_m_native_item", false): record["source_bless_raw"] = 1
	world.inventory[str(record.name)] = 3
	for id: String in ["90001", "90002", "90003"]:
		world.item_instances[id] = {"name": record.name, "record": record.duplicate(true), "level": 0, "element": "", "element_level": 0, "bless_state": "normal", "source_bless_code": 1}
	world.next_item_instance_id = 90004
	check(INV2.commit(world, [{"item_class_id": 65291, "amount": 3, "bless_raw": 1, "enchant": 0}], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue original 축복 부여 주문서 #65291 x3")
	world._sync_item_instances()
	world._update_hud()
	var bless: String = ""
	for key: String in world.inventory:
		if key.contains("축복 부여"): bless = key
	world._on_inventory_item_activated(bless)
	await _frames(20)
	var window: RefCounted = ctl.enchant_window()
	if not check(ctl.enchant_window_is_open() and window._blessing, "the 축복 부여 scroll opens the original window in blessing mode"):
		world.queue_free()
		return
	var before: int = window._candidates.size()
	var scrolls: int = int(world.inventory.get(bless, 0))
	await _touch(_point(window, "Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"))
	await _frames(10)
	var review: Node = null
	for node: Node in hud.find_children("*", "", true, false):
		if node.get_script() == preload("res://scripts/ui/original_ui/source_main_awakening_review.gd"): review = node
	if check(review != null, "강화 시작 asks the 축복 부여 confirmation"): review._accept()
	await _frames(30)
	var after: int = window._candidates.size() if ctl.enchant_window_is_open() else -1
	evidence["bless_main"] = {"before": before, "after": after, "scrolls": [scrolls, int(world.inventory.get(bless, 0))], "message": str(hud.message_label.text)}
	check(int(world.inventory.get(bless, 0)) == scrolls - 1, "the confirmation used one 축복 부여 scroll")
	check(ctl.enchant_window_is_open(), "the original enchant window is still open after 축복 부여: %s" % JSON.stringify(evidence.bless_main))
	if ctl.enchant_window_is_open():
		check(window._blessing and after >= 1 and after <= before, "it stays in blessing mode on the unblessed targets: %s" % JSON.stringify(evidence.bless_main))
	ctl.close_enchant_window()
	world.queue_free()
	await _frames(3)
