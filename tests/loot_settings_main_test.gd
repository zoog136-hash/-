extends "res://tests/hud_pickup_nearby_test.gd"
## 설정 > 조작 > 자동 획득 on actual Main (user 2026-12-23: the rows were saved
## but the game never read them). Untouched, AUTO and the 줍기 button collect
## everything as before and the window shows that; each row then does what its
## original text says. With the pack every kind is a proven original drop,
## sorted by the original ItemAcquisition table; without it the grade, order
## and weight rows run on fixture items.
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const GET := "control/ListView_AutoGet/"
## kind -> ItemClass ID.
const ITEMS: Dictionary[String, int] = {"potion":856, "scroll1":3022, "scroll2":887, "scroll3":138, "scroll4":259611, "etc1":3252, "etc2":366, "etc3":767, "etc4":6161, "gear1":480, "gear2":524, "gear3":114162}
var world: TwilightWorld
var loot: TwilightLootPickupController
var origin: Vector2
var entries: Dictionary[String, Dictionary] = {}
var ids: Dictionary[String, String] = {}

func run() -> void:
	snapshot_user("user://")
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	await frames(10)
	var original: bool = not DEF.not_installed()
	if check(QA.enter_game(world, "기사"), "real Main entry"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		prepare(original)
		untouched()
		grades()
		potions()
		if original: kinds()
		order()
		weight()
	world.queue_free()
	await frames(4)
	restore_user("user://")
	Prefs.reload_saved()
	print("LOOT_SETTINGS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, original, "every kind of the original ItemAcquisition table")))
	quit(0 if failures.is_empty() else 1)

func prepare(original: bool) -> void:
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	world._clear_drops()
	world.field_map = null
	world.astar = AStarGrid2D.new()
	world.astar.region = Rect2i(0, 0, 20, 20)
	world.astar.cell_size = Vector2.ONE * world.tile_size
	world.astar.update()
	world.ground_loot.activate("m523_land_918273")
	origin = world._cell_to_world(Vector2i(8, 8))
	world.player.global_position = origin
	world.player.movement_locked = false
	loot = world.loot_pickup
	if original:
		for kind: String in ITEMS:
			var entry: Dictionary = proven_entry(ITEMS[kind])
			if not check(not entry.is_empty(), "the original pack proves the drop of %s #%d" % [kind, ITEMS[kind]]): continue
			entry["metadata"] = D.ground_metadata(entry)
			entries[kind] = entry
	else:
		for row: Array in [["gear1", "일반", "weapon"], ["gear2", "고급", "weapon"], ["gear3", "희귀", "weapon"], ["potion", "일반", "consumable"], ["etc2", "일반", "material"]]:
			var item_name: String = "loot fixture " + str(row[0])
			world.item_weight_index[item_name] = 3
			var item: Dictionary = {"name":item_name, "grade":row[1], "slot":row[2]}
			if row[2] != "material": item["source_category_id"] = 1 if row[2] == "weapon" else 3
			entries[row[0]] = {"item_name":item_name, "metadata":{"item_record":item}}

func option(key: String, value: String) -> void: Prefs.store(GET + key, value)

func reset() -> void:
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()

func drop(kind: String, at: Vector2) -> String:
	var view: Button = world._spawn_ground_drop(str(entries[kind].item_name), at, 1, "", entries[kind].metadata)
	if not check(view != null, "drop placed: " + kind): return ""
	view.set("visible_since", Time.get_ticks_msec() - 900)
	return str(view.get_meta("id"))

func scatter() -> void:
	world._clear_drops()
	loot.map_changed()
	ids.clear()
	for kind: String in entries: ids[kind] = drop(kind, origin)

## The kinds the pickup would go for now.
func taken(automatic: bool) -> Array[String]:
	var found: Array[String] = loot._ranked_candidates(automatic, 64)
	var out: Array[String] = []
	for kind: String in ids:
		if found.has(ids[kind]): out.append(kind)
	return out

func without(kinds_left: Array) -> Array[String]:
	return ids.keys().filter(func(kind: String) -> bool: return kind not in kinds_left)

func untouched() -> void:
	scatter()
	check(taken(true) == without([]) and taken(false) == without([]), "untouched: AUTO and the button take everything")
	check(not loot.rules.filters(true) and not loot.rules.filters(false) and loot.rules.loot_first, "untouched: no item is even looked at")
	var window: RefCounted = WINDOW.new()
	for row: Array in [["Panel_1", "All"], ["Panel_2", "All"], ["Panel_3", "on"], ["Panel_4", "on"], ["Panel_5", "on"], ["Panel_6", "on"], ["Panel_7", "off"]]:
		check(window.row_value(GET + row[0], "on" if row[1] == "on" else "All" if row[1] == "All" else "50%") == row[1], "the window shows what the game does: " + row[0])
	for box: int in range(1, 5):
		for row: String in ["Panel_5", "Panel_6"]: check(window.row_value(GET + "%s/Nd_Checkbox_Group/%d" % [row, box], "off") == "on", "the window shows the box on: %s %d" % [row, box])
	check(not FileAccess.file_exists(Prefs.OPTION_PATH), "nothing is stored by looking")

func grades() -> void:
	option("Panel_2", "Premium")
	check(taken(true) == without(["gear1"]), "장비 고급 이상: " + str(taken(true)))
	option("Panel_2", "Rare")
	check(taken(true) == without(["gear1", "gear2"]), "장비 희귀 이상: " + str(taken(true)))
	check(taken(false) == without([]), "the button does not follow the AUTO row")
	reset()
	option("Panel_1", "Rare")
	var button: Array[String] = taken(false)
	check(button.has("gear3") and not button.has("gear1") and not button.has("gear2") and not button.has("etc2"), "줍기 희귀 이상: " + str(button))
	evidence["button_rare"] = button
	check(taken(true) == without([]), "AUTO does not follow the button row")
	# A drop the player touched is taken whatever its grade.
	world.player.auto_enabled = false
	var left: String = ids.gear1
	var spot: Array = world.ground_loot.records[left].position
	world.player.global_position = Vector2(float(spot[0]), float(spot[1]))
	loot.select(world.ground_loot.views[left])
	loot.request_selected()
	check(not world.ground_loot.records.has(left), "a touched low grade drop is still collected")
	ids.erase("gear1")
	world.player.global_position = origin
	# Wallet balances have no item grade.
	world.ground_loot.current_batch = ""
	var coin: Button = world._spawn_ground_drop(world.CURRENCY_DROP.DIAMOND, origin, 5, "", {"item_record":world.CURRENCY_DROP.wallet_record(world.CURRENCY_DROP.DIAMOND)})
	check(loot._ranked_candidates(false, 64).has(str(coin.get_meta("id"))), "다이아 has no grade to leave it for")
	option("Panel_6/Nd_Checkbox_Group/1", "off")
	if not DEF.not_installed(): check(not loot._ranked_candidates(true, 64).has(str(coin.get_meta("id"))), "다이아 is 재화")
	reset()

func potions() -> void:
	scatter()
	option("Panel_4", "off")
	check(taken(true) == without(["potion"]) and taken(false) == without([]), "물약 Off: " + str(taken(true)))
	reset()

func kinds() -> void:
	for row: Array in [["Panel_5", "scroll"], ["Panel_6", "etc"]]:
		for box: int in range(1, 5):
			option("%s/Nd_Checkbox_Group/%d" % [row[0], box], "off")
			check(taken(true) == without([row[1] + str(box)]), "%s box %d Off: %s" % [row[1], box, str(taken(true))])
			reset()
		option(row[0], "off")
		check(taken(true) == without([row[1] + "1", row[1] + "2", row[1] + "3", row[1] + "4"]), "%s Off: %s" % [row[1], str(taken(true))])
		check(taken(false) == without([]), "%s Off leaves the button alone" % row[1])
		reset()

	var token: Dictionary = world.DUNGEON_PLAY.local_item("TWILIGHT · 오림의 증표", 226862, 1)
	check(loot.rules._category(token) == 122, "오림의 증표 is 재화 by its declared original item")

## 아이템 우선 획득 through the real AUTO step.
func order() -> void:
	for first: bool in [true, false]:
		world._clear_drops()
		loot.map_changed()
		if not first: option("Panel_3", "off")
		world.player.auto_enabled = true
		world.player.global_position = origin
		world.auto_target_failed_paths.clear()
		var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(monster)
		monster.setup({"name":"loot order", "hp":900000, "lv":1, "mr":0, "ac":0, "ai":{"aggressive":false}}, world.player, world, null)
		monster.set_physics_process(false)
		monster.global_position = origin + Vector2(40, 0)
		var id: String = drop("etc2", origin)
		for step: int in 12:
			world.auto_attack_timer = 1.0
			loot.tick(0.1)
			world._run_auto_hunt()
		check(world.ground_loot.records.has(id) != first, "우선 획득 %s with a monster near: %s" % ["On" if first else "Off", "collected" if not world.ground_loot.records.has(id) else "left"])
		check(first or world.auto_target == monster, "Off: AUTO keeps the monster")
		monster.free()
		world.auto_target = null
		world.selected_monster = null
		for step: int in 12:
			world.auto_target_next_search_ms = 0
			loot.tick(0.1)
			world._run_auto_hunt()
		check(not world.ground_loot.records.has(id), "nothing left to attack: collected")
	world.player.auto_enabled = false
	# A manual pickup still holds AUTO with the row off.
	var far: String = drop("etc2", origin + Vector2(world.tile_size * 5.0, 0))
	loot.select(world.ground_loot.views[far])
	loot.request_selected()
	world.player.auto_enabled = true
	check(loot.mode == "manual" and loot.run_auto(), "Off: a pickup by hand still pauses AUTO")
	loot.cancel()
	world.player.auto_enabled = false
	reset()

func weight() -> void:
	scatter()
	const BALLAST := "무게 시험 짐"
	world.item_weight_index[BALLAST] = 1
	var each: int = world.carried_weight.unit(BALLAST, world.item_weight_index)
	var limit: int = world._carrying_capacity() * int(world.carried_weight.scale)
	for row: Array in [["50%", 49], ["80%", 82]]:
		option("Panel_7", row[0])
		world.inventory[BALLAST] = 0
		@warning_ignore("integer_division")
		world.inventory[BALLAST] = (limit * int(row[1]) / 100 - world._inventory_weight_units()) / each - 40
		check(taken(true).has("etc2"), "%d%%: below the limit it is collected" % row[1])
		world.inventory[BALLAST] += 41
		var over: Array[String] = taken(true)
		check(not over.has("etc2") and not over.has("gear1"), "%d%%: above the limit it is left: %s" % [row[1], str(over)])
		if entries.has("etc1"): check(over.has("etc1") and over.has("scroll2"), "%d%%: weightless items still come" % row[1])
		check(taken(false) == without([]), "%d%%: the button does not follow it" % row[1])
		reset()
		check(taken(true).has("etc2"), "Off: no limit but the bag's own")
	world.inventory.erase(BALLAST)
