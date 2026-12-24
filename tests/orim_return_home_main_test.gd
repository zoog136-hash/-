extends SceneTree
## 오림 started from 숨겨진 결계의 숲 or a 월드 던전 lobby ended with the player
## left in the 오림 stage: the place he came from declares in-Land rules
## (NoSpell, CompetitionDungeonLand …) that refused the way back.
## Actual Main with the original pack: a run started there and lost brings him
## back to the same Land and place, the save reopens there, and a 오림 stage
## itself is still entered with its own rules. Without the pack: skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const PLACES := {"m523area:10042": "숨겨진 결계의 숲"}
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIM_RETURN_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world), "character ready"):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			await QA.wait_for_aden_source(self, world)
			world.level = 85
			world.gold = 1000000000
			world.inventory["다이아"] = 100000
			if check(world.current523_aden_source_active() and world.source_dungeons.load_configured().get("ok", false), "original map and dungeon data"):
				pack_ran = true
				for id: String in PLACES:
					world.portal_cooldown = 0.0
					var moved: Dictionary = await world._current523_map_teleport_impl(id, true)
					if check(moved.get("ok", false), "%s is reached: %s" % [PLACES[id], str(moved.get("reason", ""))]): await round_trip(PLACES[id])
				for lobby: Array in [[48472, "월드 던전 대기실"]]:
					if await stand_in(lobby[0], lobby[1]): await round_trip(lobby[1])
		world.queue_free()
		await frames()
	print("ORIM_RETURN_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "오림 started and ended on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> Dictionary: return world.orim_current_land()

## The lobby's own LandTeleport box, with the rules its window waives.
func stand_in(land_id: int, label: String) -> bool:
	var rows: Script = preload("res://scripts/resources/current523_definition_rows.gd")
	for link: Dictionary in rows.rows("LandTeleportTerritories"):
		var box: Dictionary = rows.row("Territories", int(link.get("TerritoryID", 0)))
		if int(box.get("LandID", -1)) != land_id: continue
		var controller: RefCounted = world._aden_play_controller()
		world.portal_cooldown = 0.0
		var moved: bool = await controller.enter_source_land_loading(land_id, [int(box.StartX), int(box.StartY), int(box.EndX), int(box.EndY)], controller.RESUME_WAIVE)
		return check(moved and int(here().get("land_id", -1)) == land_id, "%s is reached: %s" % [label, controller.problem])
	return check(false, label + " has an entry box")

func round_trip(label: String) -> void:
	var service: Object = world.dungeon_play
	var home: Dictionary = here().duplicate(true)
	var at: Vector2 = world.player.global_position
	world.ain_service.blessing = 100
	service.state.attempts.clear()
	service.state.active = {}
	world.portal_cooldown = 0.0
	var begun: Dictionary = await service.begin_loading("orim", 2)
	if not check(begun.get("ok", false) and int(here().get("land_id", -1)) != int(home.land_id), "%s: 오림 starts: %s" % [label, str(begun.get("reason", ""))]): return
	world.portal_cooldown = 0.0
	service.finish_orim(false, int(Time.get_unix_time_from_system()))
	# The way back runs under the map loading cover.
	var until: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until and (LOADING.busy(world) or int(here().get("land_id", -1)) != int(home.land_id)): await process_frame
	await frames(30)
	evidence[label] = [int(home.land_id), int(here().get("land_id", -1)), service.orim_return_note, snappedf(world.player.global_position.distance_to(at), 1.0)]
	if not check(int(here().get("land_id", -1)) == int(home.land_id) and world.player.global_position.distance_to(at) < 400.0, "%s: the end of the run brings him back: %s" % [label, str(evidence[label])]): return
	check(world._save_game(true) == OK, label + ": saved there")
