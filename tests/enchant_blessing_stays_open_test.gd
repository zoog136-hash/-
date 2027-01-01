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
## the bag's 축복 부여 scroll opens the window; a real 강화 시작 touch blesses
## at once without a confirmation, repeated touches use no second scroll, the
## result is told in the middle of the screen, and the window is still open on
## what is left (after the last target it closes, the result seen first).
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
	check(INV2.commit(world, [{"item_class_id": 65291, "amount": 9, "bless_raw": 1, "enchant": 0}], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue original 축복 부여 주문서 #65291 x9")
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
	for want: bool in [true, false]:
		await _bless_once(world, window, bless, want)
	# The last unblessed target: its result is seen, then the window closes.
	for id: String in ["90001", "90002", "90003"]:
		if window._candidates.size() <= 1: break
		if not window._candidates.any(func(row: Dictionary) -> bool: return str(row.instance_id) == id): continue
		world.item_instances[id]["bless_state"] = "blessed"
		world.item_instances[id]["blessed"] = true
		world.item_instances[id]["source_bless_code"] = 2
		window.update(bless, world.consumable_service.bless_scroll_targets(bless).views, true)
	evidence["left"] = window._candidates.size()
	if check(window._candidates.size() == 1, "one unblessed target is left (%d)" % window._candidates.size()):
		await _bless_once(world, window, bless, true)
		check(not ctl.enchant_window_is_open(), "with no target left the window closes after the result")
	ctl.close_enchant_window()
	world.queue_free()
	await _frames(3)

func _review_shown(hud: Node) -> bool:
	return _confirmations(hud) > 0 or hud.find_children("*", "", true, false).any(func(node: Node) -> bool: return node.get_script() == preload("res://scripts/ui/original_ui/source_main_awakening_review.gd") and not node.is_queued_for_deletion())

## One 축복 부여 by real touches: at once, one scroll however often it is
## touched, the result in the middle of the screen, then the window again.
func _bless_once(world: Node, window: RefCounted, bless: String, want: bool) -> void:
	var label: String = "성공" if want else "실패"
	for i: int in range(120):
		if Time.get_ticks_msec() >= window._bless_again_at: break
		await process_frame
	if window._entry().is_empty(): window.select_target(str(window._candidates[0].target_id))
	var entry: Dictionary = window._entry()
	var start: Vector2 = _point(window, "Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant")
	var scrolls: int = int(world.inventory.get(bless, 0))
	var before: int = window._candidates.size()
	# The running world draws from the same rng once a second. It is held for the
	# one frame between this seed and the roll, or that draw takes the prepared
	# result and the scroll rolls the next one.
	var ticking: bool = world.is_processing()
	world.set_process(false)
	for value: int in range(1, 100000):
		world.rng.seed = value
		if (world.rng.randf_range(0.0, 100.0) < float(entry.success_chance)) == want:
			world.rng.seed = value
			break
	var logged: int = world.hud.log_history.size()
	var expected := RandomNumberGenerator.new()
	expected.seed = world.rng.seed
	expected.randf_range(0.0, 100.0)
	await _touch(start)
	var rolled: int = world.rng.state
	world.set_process(ticking)
	check(rolled == expected.state, label + ": the scroll's roll is the only draw since the seed")
	check(window.is_presenting() and window._presentation.get("beam", false), label + ": the original streak plays first")
	check(world.hud.log_history.size() == logged, label + ": the log does not tell it under the streak: " + str(world.hud.log_history.slice(logged)))
	# The others skip the streak (double_tap_skip_main_test) and press nothing.
	for i: int in 5: await _touch(start)
	check(not _review_shown(world.hud), label + ": no confirmation is asked")
	check(int(world.inventory.get(bless, 0)) == scrolls - 1, "%s: six quick touches use one scroll (%d -> %d)" % [label, scrolls, int(world.inventory.get(bless, 0))])
	# Then its words stand in the middle and leave without any touch.
	for i: int in range(900):
		if not window.banner_text().is_empty() or not window.is_open(): break
		await process_frame
	var last: bool = before == 1 and want
	check(not window.result_screen().is_open() and not window.is_presenting(), label + ": no 강화 결과 screen")
	var lines: PackedStringArray = window.banner_text().split(" · ")
	check(lines[0] == "축복 부여 " + label and lines.size() == (2 if want else 1), "%s: the client's words%s: %s" % [label, " and the effect" if want else "", str(lines)])
	await _frames(20)
	check(world.hud.log_history.slice(logged).any(func(line: String) -> bool: return line.begins_with("축복 부여 " + label) and line.ends_with(lines[-1] if want else "")), label + ": then the log has it, with the effect")
	var banner: Dictionary = NamedTree.locate(window._scene, window._last_out, window.P_POPUP + "/Set/EnChant_" + ("Success" if want else "Fail") + "/Text_Item")
	var node: Node2D = banner.player.source_nodes.get(banner.offset) if banner.get("ok", false) else null
	var at: Vector2 = node.get_global_transform_with_canvas().origin / root.get_visible_rect().size if node != null else Vector2.ZERO
	evidence["at " + label] = [str(at), lines]
	check(node != null and node.is_visible_in_tree() and absf(at.x - 0.5) < 0.1 and absf(at.y - 0.5) < 0.1, "%s: they are in the middle of the screen: %s" % [label, str(at)])
	await _shot("bless_%s%s" % [want, "_last" if last else ""])
	if not last:
		# The next item can be picked while the words are still there.
		var next: String = str(window._candidates[-1].target_id)
		window.select_target(next)
		check(window.selected() == next and not is_instance_valid(window._blocker) and not window.banner_text().is_empty(), label + ": the next item is picked under the words")
		window.select_target("" if want else str(entry.target_id))
	for i: int in range(300):
		if window.banner_text().is_empty(): break
		await process_frame
	check(window.banner_text().is_empty() and window.is_open() == not last, label + ": the words leave by themselves" + (" and the window with them" if last else ""))
	check(int(world.inventory.get(bless, 0)) == scrolls - 1, label + ": nothing else was used")
	var blessed: Dictionary = world.item_instances.get(str(entry.instance_id), {})
	check((str(blessed.get("bless_state", "")) == "blessed") == want, label + ": the item is " + ("blessed" if want else "kept as it was"))
	if window.is_open():
		check(window._blessing and window._candidates.size() == before - (1 if want else 0), "%s: the window stays on the unblessed targets (%d of %d)" % [label, window._candidates.size(), before])
		if want: check(window.selected().is_empty(), "성공: no other item is picked by itself")

func _shot(name: String) -> void:
	var dir: String = OS.get_environment("TWILIGHT_ENCHANT_SHOT")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
