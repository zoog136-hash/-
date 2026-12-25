extends SceneTree
## Elixir_All 엘릭서 제조 tab (user 2026-12-07 "세부 UI까지 전부 적용해"):
## the original Btn_ElixirProduction_Off shows when an ElixirCraft recipe
## exists in the world's crafting and a tap opens Elixir_Tab_Recipe in the same
## window; a craft there takes the shown materials and stays on the page. A held
## half elixir is taken from the original popup and invested with one 결정.
##   godot --headless --path <repo> --script res://tests/elixir_production_tab_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real taps
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const ELIXIR = preload("res://scripts/ui/original_ui/source_main_half_elixir_window.gd")
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ROOT := "UI/Elixir/Elixir_All.csb"
var checks: int = 0
var failures: Array[String] = []

class FakeCrafting extends RefCounted:
	var recipes: Dictionary = {}

class FakeWorld extends RefCounted:
	var crafting := FakeCrafting.new()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ELIXIR_PRODUCTION_TAB_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fake := FakeWorld.new()
	check(ELIXIR.elixir_recipe_ids(fake).is_empty() and ELIXIR.elixir_recipe_ids(null).is_empty(), "no elixir recipe, no tab")
	var text: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_stat_window.gd")
	check(text.begins_with("extends \"res://scripts/ui/original_ui/source_main_elixir_window.gd\"") and text.contains("_shared_spec()"), "the stat page shows the same 제조 tab")
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real(base)
	print("ELIXIR_PRODUCTION_TAB_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original 제조 tab on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(n: int) -> void:
	for i: int in n: await process_frame

func find_named(node: Node, scene: String, name: String) -> Node:
	if node.has_meta("original_ui_source") and str(node.name) == name and str(node.get_meta("original_ui_source").get("scene", "")) == scene and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_named(child, scene, name)
		if found != null: return found
	return null

func center_of(node: Node) -> Vector2:
	var queue: Array[Node] = [node]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		var area: Variant = n.get("_input_area")
		if area is Control and is_instance_valid(area): return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
		queue.append_array(n.get_children())
	return Vector2(-1, -1)

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func _real(base: String) -> void:
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1500:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the original main UI is bound")
	if not is_instance_valid(controller):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await frames(20)
	world.set("save_timer", -100000)
	check(SOURCE_ROWS.rows("ElixirCraft").size() > 0, "the original ElixirCraft rows load")
	var ids: Array[String] = ELIXIR.elixir_recipe_ids(world)
	check(not ids.is_empty(), "the world's crafting owns an elixir recipe")
	hud.call("open_half_elixir")
	await frames(10)
	check(controller.feature_window_is_open("half_elixir"), "the original 엘릭서 window opens")
	var tab: Node = find_named(root, ROOT, "Btn_ElixirProduction_Off")
	check(tab != null, "Btn_ElixirProduction_Off is drawn")
	if tab != null:
		await tap(center_of(tab))
		await frames(10)
		var window: RefCounted = controller.feature_window("half_elixir")
		check(window.is_open() and window.crafts_in_place() and not controller.production_window_is_open(), "the 제조 page opens in the 엘릭서 window")
		var page: RefCounted = window._recipe
		check(page != null and page.selected() == ids[0], "the page shows the first elixir recipe")
		if page != null: await _recipe_page(world, controller, window, page, ids)
	hud.call("_close_workspace")
	world.free()
	await frames(3)

const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")

func give(world: Node, id: int, amount: int) -> bool:
	return INVENTORY.commit(world, [{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func held(world: Node, id: int) -> int:
	return int(world.inventory.get(str(world.source_item_record(id).get("name", "")), 0))

## 제조 실패 횟수: only a craft that gives nothing counts, a success keeps the
## count, and 보상 받기 takes 10 for one 하프 엘릭서.
func _failures(world: Node, page: RefCounted, sure: String) -> void:
	const FAILS = preload("res://scripts/growth/elixir_craft_fails523.gd")
	var risky: String = ""
	for id: String in page._ids:
		if page.Craft.recipe_of(world, id).has("outcomes"): risky = id
	if not risky.is_empty() and FAILS.need() == 10: pass
	else:
		check(false, "the recipe that can fail and its 10 failures: %s" % [page._ids])
		return
	check(world.elixir_craft_fails == 0 and not FAILS.counts(page.Craft.recipe_of(world, sure)), "a sure recipe counts no failure")
	page._select(risky)
	await frames(3)
	check(gauge(page) == "00 / 10" and not shown(page, "Btn_Reward/Normal"), "제조 실패 횟수 starts at 0: " + gauge(page))
	var materials: Array = page._materials(world._craft_quote(risky, 1))
	for row: Dictionary in materials: check(give(world, int(row.id), int(row.need) * 12), "materials of %s" % row.name)
	page.refresh()
	roll(world, risky, true)
	page._confirmed(1, risky, 1)
	await close_result(world)
	check(world.elixir_craft_fails == 1 and gauge(page) == "01 / 10", "an empty craft counts one: " + gauge(page))
	roll(world, risky, false)
	page._confirmed(1, risky, 1)
	await close_result(world)
	check(world.elixir_craft_fails == 1, "a success keeps the count")
	roll(world, risky, true)
	world.source_save_blocked = true
	page._confirmed(1, risky, 1)
	await close_result(world)
	check(world.elixir_craft_fails == 1, "a refused save counts nothing")
	world.source_save_blocked = false
	world.elixir_craft_fails = 9
	var half: int = held(world, 185094)
	page.refresh()
	await press_reward(page)
	check(world.elixir_craft_fails == 9 and held(world, 185094) == half, "nothing to take at 9")
	roll(world, risky, true)
	page._confirmed(1, risky, 1)
	await close_result(world)
	world.elixir_craft_fails += 1
	page.refresh()
	check(gauge(page) == "11 / 10" and shown(page, "Btn_Reward/Normal") and shown(page, "Fx_Gauge"), "보상 받기 lights up at 10: " + gauge(page))
	world.source_save_blocked = true
	await press_reward(page)
	check(world.elixir_craft_fails == 11 and held(world, 185094) == half, "a refused save keeps the count and gives nothing")
	world.source_save_blocked = false
	await press_reward(page)
	check(world.elixir_craft_fails == 1 and held(world, 185094) == half + 1 and gauge(page) == "01 / 10", "one touch: 10 failures for one 하프 엘릭서, the rest stays")
	await press_reward(page)
	check(world.elixir_craft_fails == 1 and held(world, 185094) == half + 1, "only once")
	world.elixir_craft_fails = 0
	world._load_game(true)
	await frames(3)
	check(world.elixir_craft_fails == 1 and held(world, 185094) == half + 1, "count and reward are read back")
	page._select(sure)

## Sets the draw of the next craft to an empty (or a giving) result.
func roll(world: Node, recipe: String, empty: bool) -> void:
	while true:
		var state: int = world.rng.state
		var at: int = world.rng.randi_range(0, 999999)
		var sum: int = 0
		for outcome: Dictionary in world.crafting.recipes[recipe].outcomes:
			sum += int(outcome.probability)
			if at < sum:
				if bool(outcome.get("empty_result", false)) == empty:
					world.rng.state = state
					return
				break

func close_result(world: Node) -> void:
	await frames(4)
	world.hud.original_main_ui_controller.close_feature_windows("half_elixir")
	await frames(2)

func part(page: RefCounted, path: String) -> Node2D:
	var at: Dictionary = page._locate(page._scene, page._out, page.FAILS + path)
	return at.player.source_nodes[at.offset] if at.get("ok", false) else null

func shown(page: RefCounted, path: String) -> bool:
	return part(page, path).is_visible_in_tree()

func gauge(page: RefCounted) -> String:
	return "".join(part(page, "Label_Num_1").get_meta("source_text").source_lines) if shown(page, "Label_Num_1") else ""

func press_reward(page: RefCounted) -> void:
	await tap(center_of(part(page, "Btn_Reward").get_meta("source_button")))

func _recipe_page(world: Node, controller: Node, window: RefCounted, page: RefCounted, ids: Array[String]) -> void:
	world.level = 90
	check(give(world, 4141, 30) and give(world, 185094, 40), "pure and half elixirs are held")
	page.refresh()
	check(page._materials(world._craft_quote(ids[0], 1))[0].held == 30, "the place shows the held 퓨어 엘릭서")
	var scene: Node2D = page._scene
	page._add(1)
	check(page._count == 2 and is_same(page._scene, scene), "a count press keeps the built page")
	page._set_count(1)
	var half: int = held(world, 185094)
	page._confirmed(1, ids[0], 1)
	await frames(4)
	check(held(world, 4141) == 20 and held(world, 185094) == half + 1, "the craft takes 10 퓨어 엘릭서 and gives one 하프 엘릭서")
	check(window.is_open() and page.is_open() and not controller.production_window_is_open(), "the finished craft stays on the 제조 page")
	await _failures(world, page, ids[0])
	half = held(world, 185094) - 1
	controller.close_feature_windows("half_elixir")
	window._leave_recipe()
	check(not window.crafts_in_place(), "엘릭서 leads back to the 능력치 page")
	# 복 용 -> 전체 복용, then the arrows and one 능력치 결정.
	window._charge()
	check(window._take_rows()[0].held == half + 1 and not window._take.is_empty(), "복 용 opens the popup with the held elixirs")
	window._take_pressed(185094, true)
	check(held(world, 185094) == 0 and int(world.half_elixir.state.points) == half + 1, "전체 복용 takes the whole stack in one use")
	var id: String = window._rows.keys()[0]
	var cost: int = int(world.half_elixir.source.rules[id].raw.Cost)
	scene = window._scene
	window._step(id, 1)
	window._step(id, 1)
	window._step(id, -1)
	check(window.staged == {id:1} and world.half_elixir.state.allocations.is_empty() and is_same(window._scene, scene), "the arrows only stage points, in the built window")
	window._decide()
	check(world.half_elixir.state.allocations == {id:1} and world.half_elixir.points_used() == cost and window.staged.is_empty(), "능력치 결정 invests the staged points")
	# Several abilities are one decision: one save, or nothing at all.
	var more: Array = window._rows.keys().filter(func(other: String) -> bool: return other != id).slice(0, 3)
	for other: String in more: window._step(other, 1)
	var wanted: Dictionary = window.staged.duplicate()
	var revision: int = int(world.half_elixir.state.revision)
	world.half_elixir.busy = true
	check(not window._decide().ok and window.staged == wanted and world.half_elixir.state.allocations == {id:1}, "a refused decision keeps every staged point")
	world.half_elixir.busy = false
	var decided: Dictionary = window._decide()
	check(decided.ok and not wanted.is_empty() and int(world.half_elixir.state.revision) == revision + 1 and wanted.keys().all(func(other: String) -> bool: return int(world.half_elixir.state.allocations.get(other, 0)) == wanted[other]), "%d abilities in one save" % wanted.size())
	# The 스 탯 page spends a held 엘릭서 on the chosen stat.
	check(give(world, 4151, 2), "엘릭서 are held")
	var hud: Node = world.get("hud")
	hud.call("open_stat_distribution")
	var stats: RefCounted = controller.feature_window("stat_points")
	check(stats.is_open() and stats._take_rows()[0].held == 2, "the 스 탯 page lists the held 엘릭서")
	stats._toggle_take()
	stats._take_pressed(4151, false)
	check(stats._values().points == 1 and stats._take.is_empty(), "one 엘릭서 gives one point to place")
	var before: int = int(world.wis_stat)
	stats._step("WIS", 1)
	stats._step("WIS", 1)
	check(int(world.wis_stat) == before and stats.staged == {"WIS":1}, "nothing is spent before 스탯 결정")
	stats._decide()
	check(int(world.wis_stat) == before + 1 and held(world, 4151) == 1 and world.consumable_service.elixirs_used == 1, "스탯 결정 uses that 엘릭서 on the stat")
