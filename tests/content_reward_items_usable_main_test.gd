extends SceneTree
## Items received from 패스, 출석 and 우편 were stored as a separate
## "<이름> [523:번호]" piece: the bag answered "이 아이템은 직접 사용할 수
## 없습니다", crafting did not count them and they never joined the held stack.
## Actual Main at 2000x897 with the original pack: a mail is received by touch,
## its items join the ordinary stacks, the 다이아몬드 is used by touch, the
## 각성서 조각 counts as a craft material, everything survives save and reload,
## and a piece an older build stored is exchanged once, unit for unit.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const POTION := 233
const JEWEL := 549
const PIECE := 98454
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
		printerr("CONTENT_REWARD_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	await frames(6)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		await start()
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller):
			pack_ran = true
			await original()
		world.queue_free()
		await frames()
	print("CONTENT_REWARD_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "receiving and using 우편 items by touch")))
	quit(0 if failures.is_empty() else 1)

func source_button(node: Node, wanted: Callable) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and wanted.call(source): return source._input_area
	for child: Node in node.get_children():
		var found: Control = source_button(child, wanted)
		if found != null: return found
	return null

func press(label: String, wanted: Callable) -> bool:
	var target: Control = source_button(hud, wanted)
	if not check(target != null, label + " is on the screen"): return false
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

func units(id: int) -> int:
	var sum: int = 0
	for name: Variant in world.inventory:
		if str(name).ends_with("원본#%d" % id) or str(name).ends_with("[523:%d]" % id): sum += int(world.inventory[name])
	return sum

func pieces() -> Array: return world.inventory.keys().filter(func(name: Variant) -> bool: return str(name).contains("[523:"))

func original() -> void:
	var runtime: RefCounted = world.unconfirmed523
	if not check(runtime.source.ready() and runtime.problem.is_empty(), "the content service is ready: " + str(runtime.problem)): return
	var before: Dictionary = {}
	for id: int in [POTION, JEWEL, PIECE]: before[id] = units(id)
	var rewards: Array = [{"kind":"item","id":POTION,"amount":30}, {"kind":"item","id":JEWEL,"amount":5}, {"kind":"item","id":PIECE,"amount":3}]
	var mailed: Dictionary = runtime.domains.mailbox.deposit(runtime.state.domains.mailbox, "운영자", "보상", rewards, "", 1)
	if not check(mailed.get("ok", false), "a mail waits: " + str(mailed.get("error", ""))): return
	runtime.state.domains.mailbox = mailed.state
	hud._navigate("post")
	await frames(8)
	if not await press("모두 받기", func(source: Object) -> bool: return str(source._activation.get_method()) == "_claim_all"): return
	for id: int in [POTION, JEWEL, PIECE]:
		var added: int = {POTION:30, JEWEL:5, PIECE:3}[id]
		check(units(id) == before[id] + added, "#%d arrives once: %d + %d = %d" % [id, before[id], added, units(id)])
	check(pieces().is_empty(), "they join the ordinary stacks: " + str(pieces()))

	exact("a mail beside held stacks")
	await same_item_twice(runtime)
	await use_jewel()
	var kept: Array = [units(POTION), units(JEWEL), units(PIECE)]
	# What an older build left in the bag.
	world.inventory["각성서 조각 [523:%d]" % PIECE] = 4
	world.item_instances["900001"] = {"name":"각성서 조각 [523:%d]" % PIECE, "level":0, "source_reward_quantity":4, "bless_code":1, "blessed":false, "bless_state":"normal",
		"record":{"name":"각성서 조각 [523:%d]" % PIECE, "type":"원본 아이템", "slot":"", "grade":"일반", "source":"lineagem_patch523", "source_snapshot":"patch523", "sourceId":"m523:item:%d" % PIECE, "source_item_class_id":PIECE, "source_reward_quantity":4}}
	world.item_instances["900002"] = world.item_instances["900001"].duplicate(true)
	world.item_instances["900002"].source_reward_quantity = 2
	world.item_instances["900002"].record.source_reward_quantity = 2
	world.inventory["각성서 조각 [523:%d]" % PIECE] = 6
	world.mark_ownership_changed()
	full_bag()
	var bag: Dictionary = world.inventory.duplicate(true)
	var owned: Dictionary = world.item_instances.duplicate(true)
	if not check(world._save_game(true) == OK, "saved with an older build's two pieces in a full bag"): return
	# The exchange itself cannot be saved: nothing changes, and it waits.
	world.unconfirmed523._reissue_checked = false
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	world.unconfirmed523.advance_time()
	world.equipment_collections.test_save_writer = Callable()
	check(world.inventory == bag and world.item_instances.keys() == owned.keys() and pieces().size() == 1, "a failed save leaves the pieces as they were")
	world.queue_free()
	await frames()
	await start()
	world.unconfirmed523.advance_time()
	check([units(POTION), units(JEWEL), units(PIECE)] == [kept[0], kept[1], kept[2] + 6] and pieces().is_empty(), "after a reload the old piece is the original item, unit for unit: %s %s" % [[units(POTION), units(JEWEL), units(PIECE)], pieces()])
	world.unconfirmed523.advance_time()
	check(units(PIECE) == kept[2] + 6, "only once")
	world.queue_free()
	await frames()
	await start()
	check(units(PIECE) == kept[2] + 6 and pieces().is_empty(), "and stays so after another reload: %d %s" % [units(PIECE), pieces()])

func use_jewel() -> void:
	hud._close_workspace()
	await frames(4)
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(8)
	var wanted: Callable = func(source: Object) -> bool: return str(source._activation.get_method()) == "select_reference" and str(source._activation.get_bound_arguments()[0]).get_slice("@@@", 0).ends_with("원본#%d" % JEWEL)
	var held: int = units(JEWEL)
	var blessing: int = int(world.ain_service.export_state().blessing)
	if await press("the 다이아몬드", wanted) and await press("the 다이아몬드", wanted):
		await frames(8)
		check(units(JEWEL) == held - 1 and int(world.ain_service.export_state().blessing) > blessing, "it is used by touch: %d left, blessing %d -> %d (%s)" % [units(JEWEL), blessing, int(world.ain_service.export_state().blessing), hud.message_label.text])
	hud.toggle_inventory()
	await frames(4)

## Every stack's units and its bag count agree.
func exact(label: String) -> void:
	for id: int in [POTION, JEWEL, PIECE]:
		var sum: int = 0
		for uid: String in world.item_instances:
			var entry: Dictionary = world.item_instances[uid]
			if int(entry.get("record", {}).get("source_item_class_id", 0)) != id: continue
			var stack: Dictionary = STACK.proof_entry(entry, uid)
			sum += int(stack.get("remaining", entry.get("source_awakening_quantity", 0)))
		check(sum == units(id), "%s: #%d has %d units in its stacks and %d in the bag" % [label, id, sum, units(id)])

## One transaction that pays with an item and gives the same item twice.
func same_item_twice(runtime: RefCounted) -> void:
	var before: int = units(JEWEL)
	var staged: Dictionary = runtime._stage_world()
	check(runtime._cost({"kind":"item", "id":JEWEL, "amount":2}, staged, runtime.context()) == "", "two are paid")
	check(runtime.stage_item(staged, JEWEL, 7) == "" and runtime.stage_item(staged, JEWEL, 11) == "", "seven and eleven are given")
	staged[runtime.SAVE_KEY] = runtime.state.duplicate(true)
	runtime.busy = true
	check(runtime._publish(staged).get("ok", false), "saved: " + str(runtime.problem))
	check(units(JEWEL) == before + 16, "two rewards of one item both count: %d -> %d" % [before, units(JEWEL)])
	exact("two rewards and a cost")
	await frames()

func full_bag() -> void:
	var bag: Object = hud.lineage_inventory_ui
	var room: int = bag._slot_capacity() - bag._project_entries(world.inventory, world.item_instances, {}, {}, {}).size()
	if room > 0: check(INV.commit(world, [{"item_class_id":248, "amount":room, "bless_raw":1, "enchant":0}], {"kind":"full_bag_test"}), "%d swords fill the bag" % room)
