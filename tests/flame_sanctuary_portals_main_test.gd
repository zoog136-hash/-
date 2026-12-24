extends SceneTree
## 화염의 성소 (Land 51191) and 화염의 핵 (51201) have monsters, but the server
## created their portals by the clock, so nobody could get in. Actual Main with
## the original pack: the three portals stand in 숨겨진 결계의 숲 at their
## authored places, a player can walk there from where the map's
## teleport into the forest arrives, level 79
## or one adena short stays and pays nothing, 100,000 adena lead in, a monster
## can be beaten and the player goes home.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const FOREST: int = 4
const MAP_TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
## UIMapArea 1531, 10042: the forest's inside in the map's 텔레포트 list. Its
## 입구 (1522) lies outside the wall, as in the original.
const AREAS: Array[String] = ["m523area:1531", "m523area:10042"]
const PRICE: int = 100000
## [EarthObjectClass, cell, Land it leads to].
const PORTALS: Array = [[10381, [33272, 32245], 51191], [10391, [33356, 32230], 51201], [10381, [33420, 32227], 51191]]
const WAIT_MSEC: int = 45000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FLAME_SANCTUARY_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	check(TOWN.standing_portals(51191).is_empty(), "only the forest has them")
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--flame-sanctuary" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("FLAME_SANCTUARY_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "화염의 성소 portals on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> int: return int(world.orim_current_land().get("land_id", -1))

func play() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		for entry: Array in PORTALS: await by_portal(entry)
	world.queue_free()
	await process_frame

func by_portal(entry: Array) -> void:
	world.level = 95
	world.portal_cooldown = 0.0
	var waive: Array = world.MAP523_ARRIVAL_WAIVE + world.DUNGEON523_ENTRY_WAIVE + ["OkPVPRevengeTeleport", "NoHellKillCount"]
	var arrival: Array = []
	for area: String in AREAS:
		var offered: Dictionary = MAP_TELEPORT.destination(area)
		if arrival.is_empty() and not offered.is_empty():
			arrival = offered.bounds
			evidence["from"] = [area, offered.name, arrival]
	if not check(not arrival.is_empty(), "the map's teleport list offers the inside of the forest"): return
	var moved: Dictionary = world.content523_enter_land(FOREST, arrival, waive)
	await process_frame
	if not check(moved.get("ok", false), "reach the forest: %s" % str(moved.get("reason", ""))): return
	var cell: Array = entry[1]
	var name: String = "the portal at %s" % [cell]
	var found: Array = world.field_map.data.npc_spawn.filter(func(npc: Dictionary) -> bool: return int(npc.source523_earth_object_class_id) == int(entry[0]) and Array(npc.source_position).map(func(v: Variant) -> int: return int(v)) == cell)
	if not check(found.size() == 1 and TOWN.is_placed_portal(found[0]) and TOWN.has_own_destination(found[0]), "%s stands once as a portal" % name): return
	var portal: Dictionary = found[0]
	check(str(portal.name).contains("화염의 성소"), "%s is named: %s" % [name, portal.name])
	var spot: Vector2 = Vector2.INF
	for radius: int in 5:
		for dx: int in range(-radius, radius + 1):
			for dy: int in range(-radius, radius + 1):
				if spot.is_finite() or maxi(absi(dx), absi(dy)) != radius: continue
				var point: Vector2 = world.field_map.coordinates.to_world(Vector2(int(cell[0]) + dx, int(cell[1]) + dy))
				if TOWN.portal_in_range(world.field_map, portal, point) and not world.field_map.path(world.player.global_position, point).is_empty(): spot = point
	if not check(spot.is_finite(), "%s can be walked to from the arrival" % name): return
	world.player.global_position = spot
	for frame: int in 5: await process_frame
	world.gold = PRICE + 7
	world.level = 79
	var low: Dictionary = await world._use_placed_portal(str(portal.id))
	check(not low.get("ok", false) and here() == FOREST and world.gold == PRICE + 7, "%s refuses level 79: %s" % [name, str(low.get("reason", ""))])
	world.level = 80
	world.gold = PRICE - 1
	world.portal_cooldown = 0.0
	var poor: Dictionary = await world._use_placed_portal(str(portal.id))
	check(not poor.get("ok", false) and here() == FOREST and world.gold == PRICE - 1, "%s refuses one adena short: %s" % [name, str(poor.get("reason", ""))])
	world.gold = PRICE + 7
	world.portal_cooldown = 0.0
	var used: Dictionary = await world._use_placed_portal(str(portal.id))
	if not check(used.get("ok", false) and here() == int(entry[2]) and world.gold == 7, "%s leads to Land %d for %d adena: %s, at %d with %d" % [name, entry[2], PRICE, str(used.get("reason", "")), here(), world.gold]): return
	var monster: Node = await living()
	if check(monster != null, "a monster of Land %d stands with its original body" % here()):
		monster.hp = 1
		monster.take_damage(1000000)
		check(monster.dead, "%s can be beaten" % monster.monster_name)
		evidence[str(cell)] = [portal.name, here(), monster.monster_name, world.field_map.data.monster_spawn.size()]
	world.portal_cooldown = 0.0
	var left: Dictionary = world.return_current523_source_to_aden()
	check(left.get("ok", false) and here() == FOREST, "and the player goes home: %s" % str(left.get("reason", "")))

func living() -> Node:
	var regions: Array = world.field_map.data.monster_spawn
	var until: int = Time.get_ticks_msec() + WAIT_MSEC
	for region: Dictionary in regions:
		var near: Dictionary = world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2((region.source_rect as Rect2i).get_center())))
		if not near.ok or world.field_map.path(world.player.global_position, near.position).is_empty(): continue
		world.player.global_position = near.position
		while Time.get_ticks_msec() < until:
			await process_frame
			for slot: Dictionary in world.field_population.slots:
				if is_instance_valid(slot.monster) and not slot.monster.dead and is_instance_valid(slot.monster.source_m_view): return slot.monster
	return null
