extends SceneTree
## 비법서 제작: registering the material, 변경 and 제 작 update the open window
## instead of mounting it again (phone: 1.0-1.9 s for one touch in this window).
## After each press every node equals the one a new window shows at that moment.
## Needs the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const GACHA = preload("res://scripts/crafting/patch523_gacha_craft.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
var world: Node
var window: RefCounted
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GACHA_CRAFT_WINDOW_UPDATE_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "GACHA_CRAFT_WINDOW_UPDATE_RESULT", "비법서 제작 window on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "요정"), "character ready"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000
		world.set_process(false)
		world.field_population.set_process(false)
		# One book paid with a stack of material, one with 아데나.
		for adena: bool in [false, true]:
			var ids: Array = GACHA.callers().filter(func(id: int) -> bool: return (int(GACHA.spec(id).material_id) == 26) == adena)
			if check(not ids.is_empty(), "a book, 아데나 %s" % adena): await presses(int(ids[0]), adena)
	world.queue_free()
	for i: int in 4: await process_frame
	print("GACHA_CRAFT_WINDOW_UPDATE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func presses(book: int, adena: bool) -> void:
	var item: Dictionary = GACHA.spec(book)
	var grants: Array = [{"item_class_id":book, "amount":3, "bless_raw":1, "enchant":0}]
	if not adena: grants.append({"item_class_id":int(item.material_id), "amount":int(item.material_amount) * 2, "bless_raw":1, "enchant":0})
	check(SUPPLY.commit(world, grants, {"kind":"test_gacha_window"}), "books and material")
	stacks()
	world.gold = 2000000000
	check(world.hud._open_original_feature("gacha_craft", [book, ""]), "the window opens")
	window = world.hud.original_main_ui_controller._feature_windows.gacha_craft
	for round_index: int in 2:
		press("register", func() -> void: window._register_material())
		for i: int in 3:
			press("변경", func() -> void: window._change())
			# The clip of the redrawn list, half way and finished.
			for frame: int in 10 + 110 * i: await process_frame
		check(window.listed.size() > 1, "a list")
		if round_index == 0: paid(int(item.change_cost))
		# With the last material the line loses its button: a new window.
		press("제 작", func() -> void: window._produce(), adena or round_index == 0)
		check(window.last_craft.get("ok", false), "made: %s" % window.last_craft.get("reason", ""))
		if window.result_window != null: window.result_window.close()
	# The material (but for 아데나) is used up now: its line loses its button.
	if not adena:
		window.refresh()
		check(window._material_owned() == 0 and shown() == remounted(), "without material")
	window.close()
	for i: int in 3: await process_frame

## Every ItemClass of the bag: the stacks are those whose proof names it.
func stacks() -> void:
	var by_class: Dictionary = {}
	var uids: Array = world.item_instances.keys()
	uids.sort()
	for uid: String in uids:
		var record: Dictionary = world.item_instances[uid].get("record", {})
		by_class.get_or_add(int(record.get("source_item_class_id", 0)), [])
		var owned: Dictionary = STACK.proof(world, uid)
		if not owned.is_empty(): by_class.get_or_add(int(owned.record.source_item_class_id), []).append([uid, owned.remaining])
	var found: int = 0
	for id: int in by_class:
		found += by_class[id].size()
		check(GACHA.stacks_of(world, id).stacks.map(func(row: Dictionary) -> Array: return [row.uid, row.owned.remaining]) == by_class[id], "the stacks of #%d" % id)
	check(found > 0, "%d stacks" % found)

## 변경 is one staged save of the price; a refused one keeps the purse, the draws
## and the list; the bars and the purse are published, no stat.
func paid(cost: int) -> void:
	var gold: int = world.gold
	var full: int = world.hud_publish_counts.full
	check(window._change().ok and world.gold == gold - cost and int(world.hud.character_state.gold) == world.gold, "변경 costs %d and shows the purse" % cost)
	check(world.hud_publish_counts.full == full, "without a full HUD publish")
	var saved: Array = [world.gold, world.rng.state]
	world._load_game(true)
	check([world.gold, world.rng.state] == saved, "the price and the draw are in the file: %s %s" % [[world.gold, world.rng.state], saved])
	var before: Array = [world.gold, world.rng.state, window.listed.duplicate(true)]
	world.equipment523.save_blocked = true
	check(not window._change().ok and [world.gold, world.rng.state, window.listed] == before, "a refused save changes nothing")
	world.equipment523.save_blocked = false

func press(label: String, action: Callable, keeps: bool = true) -> void:
	var before: Node = window._scene
	action.call()
	check((window._scene == before) == keeps, "%s keeps the mounted window: %s" % [label, keeps])
	# A clip that runs now starts again in a new window: compared at rest below.
	var kept: Dictionary = shown()
	var pictures: int = window.pictures
	var fresh: Dictionary = remounted()
	var other: Array = fresh.keys().filter(func(key: String) -> bool: return kept.get(key) != fresh[key])
	check(kept.size() == fresh.size() and other.is_empty(), "%s: as a new window, but for %s" % [label, other.slice(0, 4).map(func(key: String) -> Array: return [key, kept.get(key), fresh[key]])])
	check(pictures == window.pictures and pictures > 0, "%s: %d pictures" % [label, pictures])

func remounted() -> Dictionary:
	window._stage()
	return shown()

func shown() -> Dictionary:
	var out: Dictionary = {}
	collect(window._scene, "", out)
	return out

## Visible nodes: place, colour, text and picture.
func collect(node: Node, path: String, out: Dictionary) -> void:
	if node is CanvasItem and not node.visible: return
	var row: Array = [node.get_class()]
	if node is Node2D: row.append(node.transform)
	if node is Control: row.append_array([node.position, node.size])
	if node is CanvasItem: row.append_array([node.modulate, node.self_modulate, node.z_index])
	if node is Sprite2D and node.texture != null: row.append_array([node.texture.get_size(), hash(node.texture.get_image().get_data()) if node.texture.get_image() != null else 0])
	for key: String in ["text", "source_text", "_text", "value", "_state", "state"]:
		var value: Variant = node.get(key)
		if value is String or value is StringName or value is int or value is float or value is bool: row.append([key, value])
	out[path] = str(row)
	for index: int in node.get_child_count(): collect(node.get_child(index), path + "/%d" % index, out)
