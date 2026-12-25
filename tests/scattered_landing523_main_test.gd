extends SceneTree
## 듀펠게넌 잔당 토벌 (six Lands) and 무너지는 섬 1라운드: one original arrival box
## covers several closed rooms and every entry used to stand in the same one.
## Actual Main with the original pack: the real entries (특수 던전, 요정 숲
## 방어전, 영지 퀘스트) arrive inside the original box in more than one room, from
## every arrival a monster can be walked to, many draws reach each room with
## monsters that the box covers, a saved spot reopens on its own cell, and
## other places still arrive on their first clear cell.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const SCATTER = preload("res://scripts/maps/scattered_landing523.gd")
const CONTENT = preload("res://scripts/content523/content523.gd")
const PURGE: Array = [51122, 51132, 51142, 51152, 51162, 51172]
const ISLAND: int = 44631
## Rooms with monsters inside the arrival box.
const PURGE_ROOMS: int = 4
const ISLAND_ROOMS: int = 9
const DRAWS: int = 150
const ENTRIES: int = 6
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SCATTERED_LANDING_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	scope()
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--scattered-landing" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("SCATTERED_LANDING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "arrivals on the original terrain of actual Main")))
	quit(0 if failures.is_empty() else 1)

## Which moves are concerned at all.
func scope() -> void:
	var lands: Array = SCATTER.ARRIVALS.keys()
	lands.sort()
	check(lands == [ISLAND] + PURGE, "only these seven Lands: %s" % [lands])
	for land: int in lands:
		var box: Array = SCATTER.ARRIVALS[land]
		var cell: Array = [box[0] + 40, box[1] + 30]
		check(SCATTER.box_for(land, box) == box and SCATTER.box_for(land, CONTENT.landing_windows(box)[0]) == box, "Land %d: its box and the content travel's middle of it" % land)
		check(SCATTER.box_for(land, [cell[0], cell[1], cell[0], cell[1]]).is_empty() and SCATTER.box_for(land, [cell[0] - 3, cell[1] - 3, cell[0] + 3, cell[1] + 3]).is_empty(), "Land %d: a saved cell or its surroundings are kept" % land)
	check(SCATTER.box_for(4, SCATTER.PURGE_BOX).is_empty() and SCATTER.box_for(44641, SCATTER.ARRIVALS[ISLAND]).is_empty(), "another Land with the same numbers is not concerned")

func play() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		world.level = 95
		var special: Dictionary = {}
		for id: int in world.dungeon_play.rules.special_by_id:
			for place: Dictionary in world.dungeon_play.rules.special_by_id[id].destinations: special[int(place.place.territory.LandID)] = id
		for land: int in PURGE: entries(land, func() -> Dictionary: return by_card(special[land]), 2)
		var elf: Dictionary = CONTENT.models().elf.grades[0].route
		entries(int(elf.land_id), func() -> Dictionary: return world.content523.travel(elf), ENTRIES)
		await reopened(int(elf.land_id))
		entries(ISLAND, by_quest, ENTRIES)
		draws(ISLAND, ISLAND_ROOMS)
		draws(PURGE[0], PURGE_ROOMS)
		unchanged()
	world.queue_free()
	await process_frame

func by_card(id: int) -> Dictionary:
	world.dungeon_play.state.active = {}
	world.gold = 90000000
	world.inventory["다이아"] = 100000
	var entered: Dictionary = world.dungeon_play.begin("special", id)
	world.dungeon_play.state.active = {}
	return entered

func by_quest() -> Dictionary:
	for quest: Dictionary in CONTENT.models().tq.quests.values():
		if int(quest.land_id) == ISLAND and quest.playable:
			return world.content523.travel({"land_id":ISLAND, "box":quest.box, "targets":1, "other_prerequisites":[], "min_level":0, "max_level":0, "currency":1, "cost":0})
	return {"ok":false, "reason":"no quest"}

func here() -> Dictionary: return world.orim_current_land()

func home() -> void:
	world.portal_cooldown = 0.0
	world.return_current523_source_to_aden()

func entries(land: int, enter: Callable, count: int) -> void:
	var cells: Dictionary = {}
	for turn: int in count:
		home()
		world.portal_cooldown = 0.0
		var entered: Dictionary = enter.call()
		var at: Dictionary = here()
		if not check(entered.get("ok", false) and int(at.land_id) == land, "Land %d entered: %s" % [land, str(entered.get("reason", ""))]): return
		var box: Array = SCATTER.ARRIVALS[land]
		check(at.cell[0] >= box[0] and at.cell[0] <= box[2] and at.cell[1] >= box[1] and at.cell[1] <= box[3], "Land %d: %s is inside the original arrival box" % [land, at.cell])
		check(meets_monster(), "Land %d: a monster area can be walked to from %s" % [land, at.cell])
		cells[str(at.cell)] = true
	check(cells.size() > 1, "Land %d: %d entries do not stand on one cell: %s" % [land, count, cells.keys()])
	evidence["entries_%d" % land] = cells.keys()

## The game's own path to some clear cell of a monster area.
func meets_monster() -> bool:
	var field: Object = world.field_map
	for region: Dictionary in field.data.monster_spawn:
		var box: Rect2i = region.source_rect
		var near: Dictionary = field.nearest_clear_point(field.coordinates.to_world(Vector2(box.get_center())), 4)
		if near.ok and (near.position == world.player.global_position or not field.path(world.player.global_position, near.position).is_empty()): return true
	return false

## Every room with monsters is drawn, and none without a way to a monster.
func draws(land: int, rooms: int) -> void:
	var field: Object = world.field_map if int(here().land_id) == land else null
	if field == null:
		var moved: Dictionary = world.content523_enter_land(land, SCATTER.ARRIVALS[land], CONTENT.ENTRY_WAIVE)
		if not check(moved.ok, "Land %d entered for its rooms: %s" % [land, moved.reason]): return
		field = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var found: Array[Dictionary] = []
	var slowest: int = 0
	for turn: int in DRAWS:
		var started: int = Time.get_ticks_usec()
		var landing: Dictionary = SCATTER.choose(field, land, SCATTER.ARRIVALS[land], random)
		slowest = maxi(slowest, Time.get_ticks_usec() - started)
		if not check(not landing.is_empty(), "Land %d: draw %d finds a cell" % [land, turn]): return
		if not found.any(func(room: Dictionary) -> bool: return room.has(landing.source_cell)): found.append(room_of(field, landing.source_cell))
	check(found.size() == rooms, "Land %d: %d rooms drawn, %d have monsters" % [land, found.size(), rooms])
	for room: Dictionary in found:
		check(field.data.monster_spawn.any(func(region: Dictionary) -> bool: return room.keys().any(func(cell: Vector2i) -> bool: return region.source_rect.has_point(cell))), "Land %d: a drawn room of %d cells has monsters" % [land, room.size()])
	evidence["rooms_%d" % land] = {"cells":found.map(func(room: Dictionary) -> int: return room.size()), "slowest_draw_ms":slowest / 1000.0}

func room_of(field: Object, cell: Vector2i) -> Dictionary:
	var origin: Vector2i = field.coordinates.origin
	var room: Dictionary = {cell: true}
	var open: Array[Vector2i] = [cell]
	while not open.is_empty():
		var at: Vector2i = open.pop_back()
		for heading: int in 8:
			var to: Vector2i = at + OriginalSourceNavigation.DIRECTIONS[heading]
			if not room.has(to) and field.can_step(at - origin, heading):
				room[to] = true
				open.append(to)
	return room

## Leaving the game in one of these Lands comes back to the same cell.
func reopened(land: int) -> void:
	if not check(int(here().land_id) == land, "still in Land %d" % land): return
	var before: Array = here().cell
	if not check(world._save_game(true) == OK, "saved in Land %d" % land): return
	world._finish_background_save(true)
	world.queue_free()
	for frame: int in 6: await process_frame
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	world.player.set_physics_process(false)
	check(here().get("cell") == before and int(here().get("land_id", -1)) == land, "the saved spot %s of Land %d reopens: %s" % [before, land, here()])

func unchanged() -> void:
	world.level = 95
	for turn: int in 2:
		home()
		var entered: Dictionary = by_card(41)
		check(entered.get("ok", false) and here().cell == [32627, 32882], "버림받은 자들의 땅 keeps its arrival cell: %s" % [here()])
