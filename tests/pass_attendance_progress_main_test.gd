extends SceneTree
## 출석 stopped for good at the seventh day ("item_expired"): that day's reward
## item was removed, and the count waited for it. 패스 보상 받기 stopped the same
## way at its second tier, and 프리미엄 구매 answered "재화가 부족합니다" with
## any amount of 다이아. Actual Main at 2000x897 with the original pack, by
## touch: nine days in a row, buying both passes for their exact price, and
## receiving every tier that can still be given once; save and reload keep it.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PASS_WINDOW = preload("res://scripts/ui/original_ui/source_main_pass_window.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
## Inside the purchase time of the season that starts 2026-12-23. The whole test
## runs at this clock: the content service refuses a step older than the last
## one, so a 출석 at the real time closed the 패스 as soon as that was later.
const SEASON := 1798165021
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PASS_ATTENDANCE_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	world.unconfirmed523.test_now = SEASON
	await frames(6)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		await start()
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller) and check(world.unconfirmed523.source.ready(), "the content service is ready"):
			pack_ran = true
			await attendance()
			await passes()
		world.queue_free()
		await frames()
	print("PASS_ATTENDANCE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "출석 and 패스 by touch in the original windows")))
	quit(0 if failures.is_empty() else 1)

func source_button(node: Node, method: String, argument: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = source_button(child, method, argument)
		if found != null: return found
	return null

func press(method: String, argument: String = "") -> bool:
	var target: Control = source_button(hud, method, argument)
	if not check(target != null, "%s %s is on the screen (%s)" % [method, argument, hud.message_label.text]): return false
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(8)
	return true

func open(section: String) -> void:
	hud._close_workspace()
	await frames(4)
	hud._navigate(section)
	await frames(40)

func attendance() -> void:
	var events: Dictionary = world.unconfirmed523.state.domains.events
	var said: Array = []
	for day: int in range(1, 10):
		for key: String in events.attendance:
			if int(events.attendance[key].last_day) > 0: events.attendance[key].last_day = int(events.attendance[key].last_day) - 1
		hud.message_label.text = ""
		await open("attendance")
		events = world.unconfirmed523.state.domains.events
		said.append(str(hud.message_label.text))
	evidence["days"] = said
	var best: int = 0
	for key: String in events.attendance: best = maxi(best, int(events.attendance[key].count))
	check(best == 9, "nine days count as nine: %d" % best)
	check(said.all(func(line: String) -> bool: return line.contains("출석") and not line.contains("item_")), "each day says what happened: " + str(said))
	check(said[7].contains("축복") and said[8].contains("축복"), "the days after the removed reward pay again")
	await open("attendance")
	for key: String in world.unconfirmed523.state.domains.events.attendance: best = maxi(best, int(world.unconfirmed523.state.domains.events.attendance[key].count))
	check(best == 9, "the same day counts once")

func passes() -> void:
	var service: RefCounted = world.unconfirmed523
	world.gold = 1000000000
	world.inventory["다이아"] = 2999
	world.mark_ownership_changed()
	await open("pass")
	var window: Object = hud.original_main_ui_controller.feature_window("pass")
	if not check(window != null and window.is_open(), "the original 패스 window opens"): return
	var price: int = int(window.current().purchases[false].price.amount)
	if not await press("_buy", "false") or not await press("_accept"): return
	check(world.gold == 1000000000 - price and bool(window.current().base), "일반 구매 takes %d 아데나" % price)
	if not await press("_buy", "true") or not await press("_accept"): return
	check(int(world.inventory["다이아"]) == 2999 and not bool(window.current().premium) and str(hud.message_label.text).contains("부족"), "2,999 다이아 is refused with a reason: " + str(hud.message_label.text))
	world.inventory["다이아"] = 5000
	world.mark_ownership_changed()
	if not await press("_buy", "true") or not await press("_accept"): return
	check(int(world.inventory["다이아"]) == 2000 and bool(window.current().premium), "프리미엄 구매 takes 3,000 다이아: %d left (%s)" % [int(world.inventory["다이아"]), hud.message_label.text])
	# Every mission done.
	var pass_id: int = int(window.current().id)
	service.state.domains.events = service.domains.events.add_pass_exp(service.state.domains.events, pass_id, 100000, service.context()).state
	await open("pass")
	window = hud.original_main_ui_controller.feature_window("pass")
	var offered: int = PASS_WINDOW.receivable(window.current()).size()
	var revision: int = int(service.state.revision)
	if not await press("_receive_all"): return
	evidence["receive_all"] = [offered, str(hud.message_label.text)]
	var left: Array = PASS_WINDOW.receivable(window.current())
	check(offered > 2 and int(service.state.revision) == revision + offered and left.is_empty(), "패스 보상 받기 receives all %d offered tiers once: %d done, %d left (%s)" % [offered, int(service.state.revision) - revision, left.size(), hud.message_label.text])
	var removed: int = 0
	for tier: Dictionary in window.current().tiers:
		for premium: bool in [false, true]:
			var reward: Dictionary = tier.rewards[premium]
			if RETIRED.item(int(reward.get("item_class_id", 0))):
				removed += 1
				if bool(reward.claimed) or str(reward.reason).is_empty(): check(false, "a removed item is neither offered nor marked received: " + str(reward))
	evidence["removed_tiers"] = removed
	check(removed > 0 and world.item_instances.values().all(func(entry: Dictionary) -> bool: return not RETIRED.item(int(entry.get("record", {}).get("source_item_class_id", 0)))), "no removed item comes back")
	var kept: Array = [world.gold, int(world.inventory["다이아"])]
	hud._close_workspace()
	check(world._save_game(true) == OK, "saved")
	world.queue_free()
	await frames()
	await start()
	await open("pass")
	window = hud.original_main_ui_controller.feature_window("pass")
	check([world.gold, int(world.inventory["다이아"])] == kept and bool(window.current().premium) and PASS_WINDOW.receivable(window.current()).is_empty(), "reload keeps the purchase and the received tiers")
