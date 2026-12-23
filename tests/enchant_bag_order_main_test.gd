extends "res://tests/enchant_direct_result_test.gd"
## User report (523.1854): "강화할 때 가방 화면이 전환됐다 돌아왔다 한다".
## With the bag open (it stays open under later windows since #1888), every
## 강화 or 축복 부여 changes the bag's rows, and the bag view rebuilt its scene
## and appended it as the LAST child of the HUD canvas: the new bag drew over
## the open enchant window (same z 150) until the enchant window rebuilt its
## own scene ~90 frames later and came back on top. The rebuilt bag now takes
## its old scene's place among the siblings. Since #2113 a roll rebuilds only
## the changed line and keeps the bag's scene; a full rebuild still happens
## (another layout or picture set), so one is made here under the open window.
## Actual Main with the 523 pack at the phone's 2000x897: bag open, the scroll
## used from the bag opens the original enchant window, real 강화 시작 touches
## roll (and a 축복 부여 is committed); on every frame the enchant window must
## stay drawn above the bag, and the bag stays open and shown.
## Without the pack nothing meaningful runs (skipped marker).
const MARK := "ENCHANT_BAG_ORDER_RESULT"
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")
var _ctl: Object
var _bad: Array = []
var _frames_seen: int = 0
var _bag_rebuilds: int = 0
var _last_bag: int = 0

func _run() -> void:
	var pack: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = arg.trim_prefix("--source523-pack=")
	if not pack.is_empty():
		var saved: Dictionary = {}
		_snapshot("user://", saved)
		await _main()
		_restore("user://", saved)
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, not pack.is_empty() and evidence.has("rolls"), "bag below the enchant window on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _main() -> void:
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await _frames(60)
	preload("res://tests/qa_class_selection.gd").enter_game(world)
	for i: int in range(600):
		await process_frame
		if world.current523_aden_source_active(): break
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	if not world.current523_aden_source_active() or not is_instance_valid(ctl) or not ctl.has_method("try_open_enchant_window") or not ctl.has_method("inventory_is_open"):
		evidence["main"] = "original 523 map / original UI pack not installed: skipped"
		world.queue_free()
		await _frames(3)
		return
	_ctl = ctl
	world.save_timer = -100000
	world.gold = 10000000
	var record: Dictionary = world.patch523_equipment.record("2802").duplicate(true)
	if not check(not record.is_empty(), "original equipment 2802 (암령의 장갑)"):
		world.queue_free()
		return
	record["bless_state"] = "normal"
	if record.get("source_m_native_item", false): record["source_bless_raw"] = 1
	world.inventory[str(record.name)] = 4
	for id: String in ["90001", "90002", "90003", "90004"]:
		world.item_instances[id] = {"name": record.name, "record": record.duplicate(true), "level": 0, "element": "", "element_level": 0, "bless_state": "normal", "source_bless_code": 1}
	world.next_item_instance_id = 90005
	var scroll: String = "갑옷 마법 주문서 (각인)"
	world.inventory[scroll] = 20
	check(INV2.commit(world, [{"item_class_id": 65291, "amount": 2, "bless_raw": 1, "enchant": 0}], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue original 축복 부여 주문서 #65291 x2")
	world._sync_item_instances()
	world._update_hud()
	hud.toggle_inventory()
	await _frames(20)
	if not check(ctl.inventory_is_open(), "the original bag is open"):
		world.queue_free()
		return
	_last_bag = _bag().get_instance_id() if _bag() != null else 0
	# 1. 강화: the scroll used from the open bag, real 강화 시작 touches.
	world._on_inventory_item_activated(scroll)
	await _watch(20)
	var window: RefCounted = ctl.enchant_window()
	if not check(window != null and ctl.enchant_window_is_open(), "the scroll opens the original enchant window over the bag"):
		world.queue_free()
		return
	var used: int = int(world.inventory.get(scroll, 0))
	var rolls: int = 0
	for n: int in range(3):
		if not ctl.enchant_window_is_open(): break
		await _touch(_point(window, "Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"))
		await _watch(200)
		rolls += 1
		var screen: Variant = window.result_screen()
		if screen != null and screen.is_open():
			var input: Control = screen._scene.get_node("EnchantResultScreenTouch")
			var center: Vector2 = input.get_global_transform_with_canvas() * (input.size * 0.5)
			await _touch(center)
			await _watch(120)
			await _touch(center)
			await _watch(40)
		elif window.is_presenting():
			await _touch(_point(window, "Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"))
			await _watch(30)
	evidence["rolls"] = rolls
	evidence["rebuilds_by_rolls"] = _bag_rebuilds
	check(_bag_rebuilds == 0, "a roll keeps the bag's scene: %d rebuilds" % _bag_rebuilds)
	if check(ctl.enchant_window_is_open() and ctl.inventory_is_open(), "the enchant window and the bag are open after the rolls"):
		check(ctl._inventory_view.refresh().get("handled", false), "the bag is rebuilt under the open window")
		await _watch(120)
	evidence["scrolls_used"] = used - int(world.inventory.get(scroll, 0))
	check(rolls >= 1 and int(evidence.scrolls_used) >= 1, "강화 시작 rolled with the bag open: %s" % str([rolls, evidence.scrolls_used]))
	if ctl.enchant_window_is_open(): ctl.close_enchant_window()
	await _frames(10)
	# 2. 축복 부여 from the same open bag.
	var bless: String = ""
	for key: String in world.inventory:
		if key.contains("축복 부여"): bless = key
	if check(not bless.is_empty() and ctl.inventory_is_open(), "the bag is still open with the 축복 부여 scroll"):
		world._on_inventory_item_activated(bless)
		await _watch(20)
		window = ctl.enchant_window()
		if check(window != null and ctl.enchant_window_is_open() and window._blessing, "the 축복 부여 scroll opens the window in blessing mode"):
			var before: int = int(world.inventory.get(bless, 0))
			await _touch(_point(window, "Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"))
			await _watch(10)
			var review: Node = null
			for node: Node in hud.find_children("*", "", true, false):
				if node.get_script() == preload("res://scripts/ui/original_ui/source_main_awakening_review.gd"): review = node
			if check(review != null, "강화 시작 asks the 축복 부여 confirmation"): review._accept()
			await _watch(120)
			evidence["blessed"] = before - int(world.inventory.get(bless, 0))
			check(int(evidence.blessed) == 1, "the confirmation used one 축복 부여 scroll")
		if ctl.enchant_window_is_open(): ctl.close_enchant_window()
	evidence["frames"] = _frames_seen
	evidence["bag_rebuilds"] = _bag_rebuilds
	evidence["covered_frames"] = _bad.size()
	evidence["first_covered"] = _bad.slice(0, 3)
	check(_frames_seen > 100 and _bag_rebuilds >= 1, "the bag scene was rebuilt while the enchant window was open: %s" % str([_frames_seen, _bag_rebuilds]))
	check(_bad.is_empty(), "the bag never draws over the open enchant window (no 가방 전환): %d frames, first %s" % [_bad.size(), str(_bad.slice(0, 3))])
	check(ctl.inventory_is_open(), "the bag stays open through 강화 and 축복 부여")
	world.queue_free()
	await _frames(3)

func _bag() -> CanvasItem:
	if not _ctl.inventory_is_open(): return null
	var scene: Variant = _ctl._inventory_view.presentation().get("scene")
	return scene if scene is CanvasItem and is_instance_valid(scene) else null

## The later sibling at an equal z_index draws on top (CanvasItem order).
static func _above(a: CanvasItem, b: CanvasItem) -> bool:
	return a.z_index > b.z_index or (a.z_index == b.z_index and a.get_parent() == b.get_parent() and a.get_index() > b.get_index())

func _watch(n: int) -> void:
	for i: int in range(n):
		await process_frame
		var bag: CanvasItem = _bag()
		var window: RefCounted = _ctl.enchant_window()
		if bag == null or window == null or not _ctl.enchant_window_is_open(): continue
		var scene: Variant = window.get("_scene")
		if not scene is CanvasItem or not is_instance_valid(scene) or not (scene as CanvasItem).is_visible_in_tree(): continue
		_frames_seen += 1
		if bag.get_instance_id() != _last_bag:
			_bag_rebuilds += 1
			_last_bag = bag.get_instance_id()
		if not bag.is_visible_in_tree():
			_bad.append("frame %d: bag hidden" % _frames_seen)
		elif _above(bag, scene):
			_bad.append("frame %d: bag idx %d over enchant idx %d" % [_frames_seen, bag.get_index(), (scene as Node).get_index()])
