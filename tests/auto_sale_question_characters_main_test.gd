extends "res://tests/auto_native_stacks523_main_test.gd"
## Two real characters of one account (one save file), both with sale rules of
## an earlier version: each is asked in town on its own, sells no dropped item
## before its own answer, and its answer is saved in its own state only.
## Needs its own empty profile, as character_account_main_test does.
const ACCOUNT := preload("res://scripts/characters/account_store.gd")
const CLASSES := preload("res://scripts/characters/class_catalog.gd")
const AUTO_SCRIPT := preload("res://scripts/warehouse/inventory_automation.gd")
var store: RefCounted

func run() -> void:
	if PRESENCE.absent(self, "AUTO_SALE_CHARACTERS_RESULT", "two characters of one account asked separately"): return
	if OS.get_environment("TWILIGHT_CHARACTER_REGRESSION_ISOLATED") != "1" or FileAccess.file_exists(ACCOUNT.DEFAULT_PATH):
		printerr("AUTO_SALE_CHARACTERS_FAIL a fresh isolated profile is required")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	ACCOUNT.session.clear()
	await _characters()
	ACCOUNT.session.clear()
	print("AUTO_SALE_CHARACTERS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func _enter(id: String) -> bool:
	if not check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the lobby selects the character"): return false
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	auto = world.inventory_automation
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	return check(ACCOUNT.session.id == id and world.save_path() == store.path, "Main plays it from the one account file")

func _leave() -> void:
	check(world._save_game(true) == OK, "saved on leaving")
	await _save_worker()
	world.queue_free()
	await frames(4)

## Each character's saved answer (null: none), from the one file.
func _answers() -> Dictionary:
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.path))
	ACCOUNT.expand(payload)
	var out: Dictionary = {}
	for entry: Dictionary in payload[ACCOUNT.KEY].characters: out[entry.id] = entry.state.get("inventory_automation", {}).get("sell_confirmed")
	return out

func _characters() -> void:
	var classes := CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "class tables and a new account"): return
	var ids: Array = []
	for pair: Array in [["기사확인", 1, 1], ["요정확인", 2, 2]]:
		var made: Dictionary = store.create_character(pair[0], pair[1], pair[2], classes)
		if not check(made.get("ok", false), "character " + str(pair[0])): return
		ids.append(str(made.id))
	# Both as the earlier version left them.
	for id: String in ids:
		if not await _enter(id): return
		shard = str(world.source_item_definition(SHARD).native_record.name)
		unit = int(world.source_shop.buy_list_price(SHARD, 1).unit)
		if not check(await _give(SHARD, 50) and auto.set_target("sell", shard, "", true, 10).ok, "50 shards and a rule"): return
		auto._next_ask_ms = Time.get_ticks_msec() + 600000 # Not asked while this older state is being made.
		auto.state.erase("sell_confirmed")
		await _leave()
	check(_answers() == {ids[0]:null, ids[1]:null} and AUTO_SCRIPT._asked.is_empty(), "neither has an answer: %s" % [_answers()])
	if not await _enter(ids[0]): return
	if not check(await _wait_for_question(), "the first is asked in town"): return
	await _agree()
	check(_answers() == {ids[0]:true, ids[1]:null}, "its answer is its own: %s" % [_answers()])
	await _leave()
	if not await _enter(ids[1]): return
	var gold: int = world.gold
	var done: Dictionary = await _run_plan("sell")
	check(not done.ok and done.skipped.size() == 1 and str(done.skipped[0]).ends_with(auto.UNCONFIRMED) and world.gold == gold and _count(shard) == 50, "the second still sells nothing: %s" % [done])
	if not check(await _wait_for_question(), "and is asked in town in the same run"): return
	preload("res://scripts/ui/back_key.gd").press_escape(root)
	await frames(6)
	check(_dialog() == null and _answers() == {ids[0]:true, ids[1]:null}, "closing answers nothing")
	await _leave()
	if not await _enter(ids[1]): return
	await create_timer(2.5).timeout
	check(_dialog() == null and not auto.sale_confirmed(), "once in town while the game runs")
	world.hud.open_inventory_automation_settings("sell")
	await frames(8)
	if not check(_dialog() != null, "its settings window asks"): return
	await _agree()
	check(_answers() == {ids[0]:true, ids[1]:true}, "now both: %s" % [_answers()])
	world.hud._close_workspace()
	done = await _run_plan("sell")
	check(done.ok and world.gold == gold + 40 * unit and _count(shard) == 10, "and it sells: %s" % [done])
	await _leave()
	if not await _enter(ids[0]): return
	await create_timer(2.5).timeout
	check(auto.sale_confirmed() and _dialog() == null, "the first stays confirmed")
	gold = world.gold
	done = await _run_plan("sell")
	check(done.ok and world.gold == gold + 40 * unit and _count(shard) == 10, "with its own items: %s" % [done])
	await _leave()
