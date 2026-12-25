extends SceneTree
## Actual Main at 2000x897 with the original pack, by touch:
## - 하프 엘릭서's 복용 and 능력치 초기화 said there was no item although the bag
##   held it under its original key
## - 문양: a tap on the middle of 강화 초기화 ran the invisible 강화 정보 저장
##   over it and replaced the saved record
## - 수호성 찾기: a tap on the result at a quick slot's place went to the quick
##   slot below the window
## - 탐험 reward boxes in the bag offered no 사용
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const BAG = preload("res://scripts/ui/renewal_inventory.gd")
const ELIXIR := 185094
const CANDLE := 186024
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
		printerr("CONTENT_WINDOW_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	for kind: String in ["m523:expedition:116022:1:0", "m523:expedition:166594:1:0"]:
		check(BAG.action_for_record({"name":"탐험 상자", "slot":"material", "type":"탐험 보상", "source":"lineagem_patch523", "sourceId":kind}, "탐험 상자") == "사용", "a 탐험 reward offers 사용: " + kind)
	check(BAG.action_for_record({"name":"철", "slot":"material", "type":"재료", "sourceId":"x"}, "철") == "", "a plain material still offers nothing")
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.gold = 1000000000
			world.level = 95
			pack_ran = true
			await elixir()
			await emblem()
			await guardian()
		world.queue_free()
		await frames()
	print("CONTENT_WINDOW_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "하프 엘릭서, 문양 and 수호성 by touch in the original windows")))
	quit(0 if failures.is_empty() else 1)

func grant(id: int, amount: int) -> bool:
	return check(INV.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"content_window_test"}), "#%d x%d held: %s" % [id, amount, hud.message_label.text])

func units(id: int) -> int:
	var sum: int = 0
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % id): sum += int(world.inventory[name])
	return sum

func buttons(node: Node, method: String, argument: String, out: Array) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available():
			out.append(source._input_area.get_global_transform_with_canvas() * (source._input_area.size * 0.5))
	for child: Node in node.get_children(): buttons(child, method, argument, out)
	return out

func touch(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(8)

func press(method: String, argument: String = "") -> bool:
	var found: Array = buttons(hud, method, argument, [])
	if not check(not found.is_empty(), "%s %s is on the screen (%s)" % [method, argument, hud.message_label.text]): return false
	await touch(found[-1])
	return true

func open(section: String) -> void:
	hud._close_workspace()
	await frames(4)
	hud._navigate(section)
	await frames(20)

func elixir() -> void:
	if not grant(ELIXIR, 6) or not grant(CANDLE, 1): return
	await open("half_elixir")
	var runtime: Object = world.half_elixir
	# 복 용 opens the original list of the held elixirs; 복용 there takes one.
	if not await press("_charge"): return
	for round: int in 5:
		var points: int = int(runtime.state.points)
		if not await press("_take_pressed", "%d, false" % ELIXIR): return
		check(units(ELIXIR) == 5 - round and int(runtime.state.points) == points + 1, "복용 %d takes one 하프 엘릭서 for one point: %d left, points %d (%s)" % [round + 1, units(ELIXIR), int(runtime.state.points), hud.message_label.text])
	var bound: Array = []
	for id: String in runtime.source.profile(runtime.state.context):
		if int(runtime.source.profile(runtime.state.context)[id].raw.Cost) <= 5: bound.append(id)
	if not check(not bound.is_empty(), "something can be invested in"): return
	if not await press("_close_take"): return
	check(buttons(hud, "_take_pressed", "", []).is_empty(), "a touch beside the list closes it")
	# The arrow only stages the point; 능력치 결정 invests it.
	if not await press("_step", "\"%s\", 1" % bound[0]): return
	check(runtime.state.allocations.is_empty(), "nothing is invested before 능력치 결정")
	if not await press("_decide"): return
	check(not runtime.state.allocations.is_empty(), "a point is invested")
	if not await press("_reset") or not await press("_accept"): return
	check(units(CANDLE) == 0 and runtime.state.allocations.is_empty() and int(runtime.state.points) == 5, "능력치 초기화 takes the candle and returns the points: %d, %s (%s)" % [units(CANDLE), runtime.state.allocations, hud.message_label.text])

func emblem() -> void:
	await open("emblems")
	var reset: Array = buttons(hud, "_ask_selected", "\"reset\"", [])
	if not check(reset.size() == 1, "강화 초기화 is on the screen"): return
	check(buttons(hud, "_ask_selected", "_emblem", []).is_empty(), "no other button takes touches there")
	var state: Dictionary = world.growth.state.duplicate(true)
	hud.message_label.text = ""
	await touch(reset[0])
	evidence["emblem"] = str(hud.message_label.text)
	check(world.growth.state == state and not str(hud.message_label.text).contains("보관"), "its middle asks for the reset: " + str(hud.message_label.text))
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation": dialog.dismiss()
	await frames()

func guardian() -> void:
	world.inventory["수호석"] = 20
	world.mark_ownership_changed()
	await open("guardians")
	# Opening a slot pays nothing, so it asks nothing; 수호성 찾기 asks before the card.
	var stones: int = int(world.inventory["수호석"])
	if not await press("_slot_pressed", "source523_2022") or not await press("_info_ok"): return
	await frames(60)
	var find: Object = hud.original_main_ui_controller.feature_window("guardian_find")
	if not check(find != null and find.is_open(), "수호성 찾기 opens"): return
	check(int(world.inventory.get("수호석", 0)) == stones, "opening 수호성 찾기 pays nothing")
	if not await press("_pick"): return
	check(int(world.inventory.get("수호석", 0)) == stones and find.stage == "pick", "the card is paid only after the question")
	if not await press("_accept"): return
	await frames(60)
	if not check(find.is_open() and find.stage == "result", "a card gives its result"): return
	var slot: Control = hud.v20_quickslot_buttons[7]
	hud.message_label.text = ""
	await touch(slot.get_global_transform_with_canvas() * (slot.size * 0.5))
	await frames(20)
	check(not find.is_open() and not str(hud.message_label.text).contains("퀵슬롯"), "a tap over a quick slot closes the result: " + str(hud.message_label.text))
	hud._close_workspace()
	await frames()
