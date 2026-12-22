extends SceneTree
## A chance recipe was refused for good once one of its results was held, and
## the recipes that return a material on failure (탑 부적, 엘릭서 …) could never
## be made at all: 201 of the 361 chance recipes, always with "재료 부족".
## Actual Main at 2000x897 with the original pack, by touch in the original 제작
## window: 고급 철 is made three times in a row and a 탑 부적 once, with exact
## debits; 수호석 counts for the recipe that needs it, an ordinary success is
## not called 대성공, and save and reload keep the bag.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const PRODUCTION = preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const IRON := 379
const IRON_RECIPE := "patch523:1772"
const AMULET_RECIPE := "patch523:12842"
const GUARDIAN_RECIPE := "patch523:155922"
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
		printerr("CHANCE_CRAFT_FAIL: ", label)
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
			await twice()
			await returning()
			wallet()
		world.queue_free()
		await frames()
	print("CHANCE_CRAFT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "확률 제작 by touch in the original 제작 window")))
	quit(0 if failures.is_empty() else 1)

func press(method: String) -> bool:
	var target: Control = button(hud, method)
	if not check(target != null, "%s is on the screen (%s)" % [method, hud.message_label.text]): return false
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

func button(node: Node, method: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(child, method)
		if found != null: return found
	return null

func units(id: int) -> int:
	var sum: int = 0
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % id): sum += int(world.inventory[name])
	return sum

func twice() -> void:
	if not check(INV.commit(world, [{"item_class_id":IRON, "amount":100, "bless_raw":1, "enchant":0}], {"kind":"chance_craft_test"}), "100 철 are held: " + str(hud.message_label.text)): return
	world.gold = 1000000000
	var recipe: Dictionary = world.patch523_equipment.recipes[IRON_RECIPE]
	var needed: int = int(recipe.materials[0].quantity) if not recipe.materials.is_empty() else int(recipe.material_slots[0].candidates[0].quantity)
	# 성공 and 대성공 can name the same item.
	var names: Dictionary = {}
	for row: Dictionary in recipe.outcomes: names[str(row.get("item", ""))] = true
	for round: int in 3:
		var before: int = units(IRON)
		var held: int = made(names)
		if not await craft(IRON_RECIPE): return
		var entry: Dictionary = world.crafting_log.back() if not world.crafting_log.is_empty() else {}
		check(units(IRON) == before - needed and made(names) == held + int(entry.get("quantity", 0)), "craft %d takes %d 철 and gives its result: 철 %d -> %d, 결과 %d -> %d (%s)" % [round + 1, needed, before, units(IRON), held, made(names), hud.message_label.text])
	check(made(names) > 0, "at least one craft gave a result")
	for outcome: Dictionary in recipe.outcomes:
		if int(outcome.get("quantity", 0)) > 0: check(PRODUCTION.craft_result(world, {"recipe_id":IRON_RECIPE, "output":outcome.item, "quantity":outcome.quantity}).label == outcome.label, "%d개 is called %s" % [int(outcome.quantity), outcome.label])
	hud._close_workspace()
	var kept: Array = [units(IRON), made(names)]
	check(world._save_game(true) == OK, "saved")
	world.queue_free()
	await frames()
	await start()
	check([units(IRON), made(names)] == kept, "reload keeps the bag: %s" % [[units(IRON), made(names)]])

func craft(recipe_id: String) -> bool:
	hud._close_workspace()
	await frames(4)
	hud._navigate("crafting")
	await frames(12)
	hud.original_main_ui_controller._production_window.select_recipe(recipe_id)
	await frames(6)
	hud.message_label.text = ""
	if not await press("_craft_requested"): return false
	for page: int in 3:
		if button(hud, "_accept") != null: await press("_accept")
	await frames(20)
	return true

func made(names: Dictionary) -> int:
	var sum: int = 0
	for name: String in names: if not name.is_empty(): sum += int(world.inventory.get(name, 0))
	return sum

## 탑 부적: a failure returns one of its own materials, which the bag always
## holds, so it could never be made.
func returning() -> void:
	if not check(INV.commit(world, [{"item_class_id":19272, "amount":1, "bless_raw":1, "enchant":0}, {"item_class_id":19232, "amount":300, "bless_raw":1, "enchant":0}], {"kind":"chance_craft_test"}), "탑 부적 materials are held: " + str(hud.message_label.text)): return
	world.gold = 1000000000
	var recipe: Dictionary = world.patch523_equipment.recipes[AMULET_RECIPE]
	var before: Array = [units(19272), units(19232), world.crafting_log.size()]
	if not await craft(AMULET_RECIPE): return
	var entry: Dictionary = world.crafting_log.back() if world.crafting_log.size() > before[2] else {}
	evidence["amulet"] = [before, units(19272), units(19232), entry.get("output", ""), entry.get("quantity", 0), str(hud.message_label.text)]
	if not check(not entry.is_empty(), "the 탑 부적 is made: " + str(hud.message_label.text)): return
	var expected: Dictionary = {}
	for slot: Dictionary in recipe.material_slots: expected[int(slot.candidates[0].source_id)] = int(expected.get(int(slot.candidates[0].source_id), 0)) - int(slot.candidates[0].quantity)
	for outcome: Dictionary in recipe.outcomes:
		if str(outcome.get("item", "")) == str(entry.output) and int(outcome.quantity) == int(entry.quantity): expected[int(outcome.source_id)] = int(expected.get(int(outcome.source_id), 0)) + int(outcome.quantity); break
	for id: int in [19272, 19232]: check(units(id) == before[[19272, 19232].find(id)] + int(expected.get(id, 0)), "#%d: %d + (%d) = %d" % [id, before[[19272, 19232].find(id)], int(expected.get(id, 0)), units(id)])

func wallet() -> void:
	var book: RefCounted = world.patch523_equipment
	var items: Dictionary = {}
	for row: Dictionary in world.catalog_db["아이템"]: if not items.has(str(row.get("name", ""))): items[str(row.name)] = row
	# 수호석 is a wallet.
	world.inventory["수호석"] = 20
	var recipe: Dictionary = book.recipes.get(GUARDIAN_RECIPE, {})
	var rows: Array = []
	for slot: Dictionary in recipe.get("material_slots", []): rows.append_array(slot.candidates)
	rows = (rows if not rows.is_empty() else recipe.get("materials", [])).filter(func(row: Dictionary) -> bool: return int(row.source_id) == 147672)
	if check(not rows.is_empty(), "the recipe that needs 수호석 is known"):
		check(book.available_material(rows[0], world.inventory, items, world.item_instances, world.equipped_items, {}, false, world.gold, {}) == 20, "20 수호석 are counted for it")
