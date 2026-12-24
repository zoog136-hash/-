extends SceneTree
## Actual Main at 2000x897 with the original pack, by touch:
## - the page numbers 1-5 under the quick slots did nothing (the original page
##   area lies over them)
## - 설정 > 정보 showed the class as 캐릭터 이름, drew 결제 over 접속 종료 and a
##   logo over the coupon field; 혈맹 named the leader by class as well
## - 게임 프레임 조절 read 낮음 while the game ran at 60, and one switch read
##   differently on the 기본 and 조작 pages until it was touched
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const CLAN = preload("res://scripts/ui/original_ui/source_main_clan_window.gd")
const NAME := "시험이름"
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SETTINGS_QUICKPAGE_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller):
			world.save_timer = -100000
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			await pages()
			await drag_lock()
			await settings()
		world.queue_free()
		await frames()
	print("SETTINGS_QUICKPAGE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "quick slot pages and 설정 by touch")))
	quit(0 if failures.is_empty() else 1)

func touch(from: Vector2, to: Vector2) -> void:
	for step: Array in [[from, true], [to, false]]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = step[0]
		event.pressed = step[1]
		root.push_input(event, true)
		await process_frame
	await frames(8)

func number(group: int, page: int) -> Vector2:
	var button: Button = hud.quick_page_buttons[group * 5 + page]
	return button.get_global_transform_with_canvas() * (button.size * 0.5)

func pages() -> void:
	await frames(10)
	if not check(hud.original_main_ui_controller._quickslot_view != null and hud.original_main_ui_controller._quickslot_view.is_open(), "the original quick slots are shown"): return
	for group: int in 2:
		for page: int in [3, 1, 4, 0]:
			await touch(number(group, page), number(group, page))
			check(int(world._quickslot_pages()[group]) == page, "number %d of group %d turns to its page: %s" % [page + 1, group + 1, world._quickslot_pages()])
	await touch(number(0, 1), number(0, 3))
	check(int(world._quickslot_pages()[0]) == 0, "a touch that ends on another number turns nothing: %s" % [world._quickslot_pages()])

## 퀵 슬롯 좌/우 드래그 잠금 by real gestures. Untouched a swipe turns the page;
## locked it does nothing, from an empty and from a filled slot, while the page
## numbers, the pull for AUTO and the long hold that moves a slot still work.
func gesture(slot: int, by: Vector2, hold: float = 0.0) -> void:
	var control: Control = hud.original_quickslot_control(slot)
	var from: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	for index: int in 7:
		var event: InputEvent = InputEventScreenDrag.new() if index > 0 and index < 6 else InputEventScreenTouch.new()
		event.index = 1
		event.position = from + by * minf(index / 5.0, 1.0)
		if index == 0: event.pressed = true
		elif index < 6: event.relative = by / 5.0
		root.push_input(event, true)
		await process_frame
		if index == 0 and hold > 0.0:
			var until: int = Time.get_ticks_msec() + int(hold * 1000.0)
			while Time.get_ticks_msec() < until: await process_frame
	await frames(8)

func drag_lock() -> void:
	const LAYOUT := preload("res://scripts/ui/reference_layout.gd")
	var left := Vector2(-LAYOUT.QUICK_PAGE_SWIPE_DISTANCE - 40.0, 0)
	var item: String = ""
	for key: String in world.inventory:
		if int(world.inventory[key]) > 0 and world._quickslot_registration_error("item", key).is_empty() and world._quickslot_auto_allowed({"kind":"item", "id":key}): item = key
	if not check(not item.is_empty(), "an item for a slot"): return
	for filled: bool in [false, true]:
		for index: int in world.quickslots.size(): world._on_quickslot_edit_requested("clear", index, -1)
		await frames(12)
		if filled: world._on_quickslot_assignment_requested(0, "item", item)
		await frames(4)
		check((world.quickslots[0] as Dictionary).is_empty() != filled, "slot ready")
		var named: String = "filled" if filled else "empty"
		await gesture(0, left)
		check(int(world._quickslot_pages()[0]) == 1, "untouched, %s slot: a swipe turns the page: %s" % [named, world._quickslot_pages()])
		await touch(number(0, 0), number(0, 0))
		PREFS._cache[PREFS.DRAG_LOCK_KEY] = "on"
		var slots: String = JSON.stringify(world.quickslots)
		await gesture(0, left)
		check(int(world._quickslot_pages()[0]) == 0 and JSON.stringify(world.quickslots) == slots, "locked, %s slot: a swipe does nothing: %s" % [named, world._quickslot_pages()])
		await touch(number(0, 2), number(0, 2))
		check(int(world._quickslot_pages()[0]) == 2, "locked: the page number still turns it")
		await touch(number(0, 0), number(0, 0))
		if filled:
			var was: bool = bool(world.quickslots[0].get("auto", false))
			await gesture(0, Vector2(0, (LAYOUT.AUTO_DISTANCE + 20.0) * (-1.0 if not was else 1.0)))
			if bool(world.quickslots[0].get("auto", false)) == was: await gesture(0, Vector2(0, (LAYOUT.AUTO_DISTANCE + 20.0) * (1.0 if not was else -1.0)))
			check(bool(world.quickslots[0].get("auto", false)) != was, "locked: the pull still switches AUTO")
			var second: Control = hud.original_quickslot_control(2)
			var first: Control = hud.original_quickslot_control(0)
			await gesture(0, second.get_global_transform_with_canvas() * (second.size * 0.5) - first.get_global_transform_with_canvas() * (first.size * 0.5), LAYOUT.TOUCH_HOLD_SECONDS + 0.15)
			check((world.quickslots[0] as Dictionary).is_empty() and not (world.quickslots[2] as Dictionary).is_empty(), "locked: a long hold still moves the slot")
		PREFS._cache.erase(PREFS.DRAG_LOCK_KEY)

func shown_texts(node: Node, out: Array = []) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	var label: Variant = node.get_meta("source_text") if node.has_meta("source_text") else null
	if is_instance_valid(label): out.append(str(label.original_options.get("text", "")))
	for child: Node in node.get_children(): shown_texts(child, out)
	return out

func settings() -> void:
	world.character_display_name = NAME
	hud._navigate("settings")
	await frames(20)
	var window: Object = hud.original_main_ui_controller.feature_window("options")
	if not check(window != null and window.is_open(), "the original 설정 opens"): return
	check(window.row_value(PREFS.FPS_KEY, "Low") == "Normal" and PREFS.active_fps() == 60, "an untouched frame setting reads as the 60 it runs at: " + window.row_value(PREFS.FPS_KEY, "Low"))
	var values: Dictionary = {}
	for tab: String in ["game", "control"]:
		for control: Dictionary in window.controls(tab):
			if control.kind in ["action", "slider"]: continue
			var one: String = window._canonical(control.key)
			var value: String = window.row_value(control.key, control.get("default", ""))
			if values.has(one): check(values[one] == value, "%s reads the same on both pages: %s / %s" % [one, values[one], value])
			values[one] = value
	window._tab_requested("info")
	await frames(20)
	var texts: Array = shown_texts(window._scene)
	check(NAME in texts, "캐릭터 이름 is the character's name: " + str(texts))
	check("접속 종료" in texts and not texts.any(func(text: String) -> bool: return text.contains("결제")), "접속 종료 is not drawn over 결제")
	check(CLAN._leader(world) == NAME, "the clan leader is named by the character's name")
	hud._close_workspace()
	await frames()
