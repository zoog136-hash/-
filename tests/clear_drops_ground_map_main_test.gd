extends SceneTree
## Real Main: _clear_drops clears the floor of the map the ground owner shows.
## On the Aden field that owner map is a 523 land id (m523_land_*), while
## world.active_map_id stays "aden_world"; clearing only active_map_id left
## every visible drop behind.
## Needs --source523-pack; with --patch523-world-links Main opens the real
## source field (m523_land_*), without it a separate land id is activated.
const QA = preload("res://tests/qa_class_selection.gd")
var passed := 0
var failed := 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		failures.append(label)
		print("CLEAR_DROPS_MAP_FAIL ", label)

func _count(loot: Object, map_id: String) -> int:
	var count := 0
	for record: Dictionary in loot.records.values():
		if str(record.get("map_id", "")) == map_id: count += 1
	return count

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"CLEAR_DROPS_MAP_RESULT","original items on the Aden floor"):return
	root.size = Vector2i(1280, 720)
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	if not QA.enter_game(world):
		print("CLEAR_DROPS_MAP_FAIL enter")
		quit(1)
		return
	await QA.wait_for_aden_source(self, world)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	var loot: Object = world.ground_loot
	print("CLEAR_DROPS_MAP source_active=", world.current523_aden_source_active(), " problem=", world.current523_aden_play_problem)
	var ground_map: String = str(loot.current_map)
	print("CLEAR_DROPS_MAP active=", world.active_map_id, " ground=", ground_map)
	if ground_map == "":
		# The floor owner activates only once Main has its original 523 data.
		print("CLEAR_DROPS_MAP_FAIL floor owner inactive: run with --source523-pack=<pack>")
		quit(1)
		return
	# Hunting adena is paid on the kill (hunt_adena523) and never lies on the
	# floor, so drop real items of the original catalog.
	var items: Array = world.loot_catalog.by_name.keys().slice(0, 3)
	check(items.size() == 3 and not items.has("아데나"), "three real items to drop")
	world._clear_drops()
	var at: Vector2 = world.player.global_position
	for i: int in range(3):
		world._spawn_ground_drop(items[i], at, 1)
	for i: int in range(4): await process_frame
	check(_count(loot, ground_map) >= 3, "drops recorded on the ground owner's map")
	check(loot.views.size() >= 3, "drops shown")
	world._clear_drops()
	for i: int in range(2): await process_frame
	check(_count(loot, ground_map) == 0, "no record left on the ground owner's map")
	check(loot.views.is_empty(), "no floor view left")
	# Without the world-links pack Main stays on aden_world; activate a
	# separate floor map the way the source field does (activate(field map id)).
	if ground_map == str(world.active_map_id):
		loot.activate("m523_land_probe")
		for i: int in range(2):
			world._spawn_ground_drop(items[i], at, 1)
		for i: int in range(4): await process_frame
		check(_count(loot, "m523_land_probe") >= 2, "drops recorded on a separate land map")
		world._clear_drops()
		for i: int in range(2): await process_frame
		check(_count(loot, "m523_land_probe") == 0, "separate land map floor cleared")
		check(loot.views.is_empty(), "separate land map views cleared")
		loot.activate(ground_map)
	# A record on another map is kept.
	loot.records["other_map_probe"] = {"id":"other_map_probe", "map_id":"__other_map__", "state":"ground", "expires_at":Time.get_unix_time_from_system() + 600.0, "position":[0.0, 0.0], "item_name":"아데나", "quantity":1}
	world._clear_drops()
	check(loot.records.has("other_map_probe"), "other maps keep their floor")
	loot.records.erase("other_map_probe")
	print("CLEAR_DROPS_MAP_RESULT ", JSON.stringify({"checks":passed+failed,"failures":failures}))
	quit(0 if failed == 0 else 1)
