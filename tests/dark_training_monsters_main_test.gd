extends SceneTree
## 어둠의 수련 던전 1~4층 (Lands 48401-48431): anyone can walk in, but every
## monster pack is a DaynightSpawnPack and was held, so floors 1-3 were empty
## and floor 4 had one hidden 감시자 only. Actual Main with the original pack:
## the walk-in portal or the stairs lead to each floor, each of its four [낮]
## kinds stands there with its original body, and on floor 4 the boss 칠흑의
## 군단장 듀라한 stands where the player can walk to.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
## [floor, Land the player walks in from, its [낮] NpcClasses].
const FLOORS: Array = [[48401, 4, [75411, 75421, 75431, 75441]], [48411, 48401, [75451, 75461, 75471, 75481]],
	[48421, 48411, [75611, 75621, 75631, 75641]], [48431, 48421, [75651, 75661, 75671, 75681]]]
const BOSS: int = 75881
const LEVEL: int = 95
const WAIT_FRAMES: int = 600
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DARK_TRAINING_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--dark-training" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("DARK_TRAINING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "어둠의 수련 던전 monsters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> int: return int(world.orim_current_land().get("land_id", -1))

static func npc_of(region: Dictionary) -> int: return int(str(region.source_m_key).split(":")[2])

func play() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		for floor_row: Array in FLOORS:
			world.level = LEVEL
			if walk_in(floor_row[1], floor_row[0]): await inhabited(floor_row[0], floor_row[2])
	world.queue_free()
	await process_frame

func walk_in(from: int, land: int) -> bool:
	var controller: RefCounted = world._aden_play_controller()
	for portal: Dictionary in DEF.related("Portal", "SourceLandID", from):
		if int(DEF.row("Territories", int(portal.TargetTerritoryID)).get("LandID", -1)) != land: continue
		world.portal_cooldown = 0.0
		var walked: Dictionary = controller.use_walk_in_portal(int(portal.ID))
		return check(walked.ok and here() == land, "Land %d leads to %d: %s" % [from, land, str(walked.get("reason", ""))])
	return check(false, "a portal from Land %d to %d" % [from, land])

func inhabited(land: int, kinds: Array) -> void:
	var regions: Array = world.field_map.data.monster_spawn
	var arrival: Vector2 = world.player.global_position
	var shown: Dictionary = {}
	for kind: int in kinds:
		var own: Array = regions.filter(func(region: Dictionary) -> bool: return npc_of(region) == kind)
		if check(not own.is_empty(), "Land %d places %d" % [land, kind]): shown[kind] = await stands(own[0])
	if land == 48431:
		var bosses: Array = regions.filter(func(region: Dictionary) -> bool: return npc_of(region) == BOSS)
		if check(bosses.size() == 1 and bosses[0].mode == "boss", "Land %d places its boss once" % land):
			shown[BOSS] = await stands(bosses[0])
			var living: Node = alive(bosses[0])
			check(living != null and living.shows_boss_marker(), "the boss carries its mark")
			check(living != null and not world.field_map.path(arrival, living.global_position).is_empty(), "the player can walk from the arrival to the boss")
	evidence[str(land)] = {"regions":regions.size(), "shown":shown}

func alive(region: Dictionary) -> Node:
	for slot: Dictionary in world.field_population.slots:
		if slot.region.id == region.id and is_instance_valid(slot.monster) and not slot.monster.dead: return slot.monster
	return null

## The name of a living monster of `region` with its original body, or "".
func stands(region: Dictionary) -> String:
	var field: Object = world.field_map
	var near: Dictionary = field.nearest_clear_point(field.coordinates.to_world(Vector2((region.source_rect as Rect2i).get_center())))
	if near.ok: world.player.global_position = near.position
	for frame: int in WAIT_FRAMES:
		await process_frame
		var monster: Node = alive(region)
		if monster != null and is_instance_valid(monster.source_m_view): return "" if not check(monster.hp > 0, "%s lives" % monster.monster_name) else str(monster.monster_name)
	check(false, "%s stands with its original body" % region.id)
	return ""
