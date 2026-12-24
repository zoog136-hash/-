extends SceneTree
## 과거의 말하는 섬 (SpecialDungeon 262, Land 49362): every monster of the island
## carries server set 1304 (the new servers), so the dungeon was empty. Actual
## Main with the original pack: the 특수 던전 card leads in for its price, the
## monsters stand all over the island with their original bodies, one can be
## beaten, and 나가기 leads home. Other server sets stay closed.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const OPENED = preload("res://scripts/monsters/spawn_server_sets523.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const CARD: int = 262
const LAND: int = 49362
const WAIT_MSEC: int = 45000
## 골렘 (sprite 49): only this island uses its body.
const GOLEM: int = 91892
## Kinds visited, spread over the kinds of the island.
const VISITS: int = 6
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PAST_ISLAND_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	check(OPENED.OPENED == [1304] and SPAWNS.local_server_set({}, 1304) and not SPAWNS.local_server_set({}, 1254) and not SPAWNS.local_server_set({}, 274), "only the island's own server set is opened")
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--past-island" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("PAST_ISLAND_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "과거의 말하는 섬 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> int: return int(world.orim_current_land().get("land_id", -1))

static func npc_of(region: Dictionary) -> int: return int(str(region.source_m_key).split(":")[2])

## No other Land's spawn view carries the set.
func table() -> void:
	var lands: Dictionary = {}
	for view: Dictionary in DEF.rows_matching("NpcSpawnPackNpcClassView", "ServerLimitSetID", {1304: true}):
		for link: Dictionary in DEF.related("NpcSpawnPackTerritory", "NpcSpawnPackID", int(view.NpcSpawnPackID)):
			lands[int(DEF.row("Territories", int(link.TerritoriesID)).get("LandID", -1))] = true
	check(lands.keys() == [LAND], "server set 1304 spawns on this island only: %s" % [lands.keys()])

func play() -> void:
	table()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		await island()
	world.queue_free()
	await process_frame

func island() -> void:
	world.level = 85
	world.gold = 10000000
	var entered: Dictionary = world.dungeon_play.begin("special", CARD)
	if not check(entered.get("ok", false) and here() == LAND, "the card leads to the island: %s" % str(entered.get("reason", ""))): return
	var arrival: Vector2 = world.player.global_position
	var regions: Array = world.field_map.data.monster_spawn
	var by_kind: Dictionary = {}
	for region: Dictionary in regions:
		if not by_kind.has(npc_of(region)): by_kind[npc_of(region)] = region
	evidence["regions"] = regions.size()
	evidence["kinds"] = by_kind.size()
	check(by_kind.size() >= 20, "the island places its kinds: %d" % by_kind.size())
	var kinds: Array = by_kind.keys()
	kinds.sort()
	var shown: Array = []
	var reached: int = 0
	check(kinds.all(func(kind: int) -> bool: return int(DEF.row("NpcClass", kind).Sprite) != 33), "the werewolf, whose body cannot be read, does not stand unseen")
	var visits: Array = [GOLEM]
	for index: int in mini(VISITS, kinds.size()): visits.append(kinds[index * kinds.size() / VISITS])
	if not check(by_kind.has(GOLEM), "the golem is placed"): return
	for kind: int in visits:
		var region: Dictionary = by_kind[kind]
		var near: Dictionary = world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2((region.source_rect as Rect2i).get_center())))
		if not check(near.ok, "%d has room to stand" % kind): continue
		if not world.field_map.path(arrival, near.position).is_empty(): reached += 1
		world.player.global_position = near.position
		var monster: Node = await standing(region)
		if not check(monster != null, "%d stands with its original body" % kind): continue
		shown.append(monster.monster_name)
		monster.hp = 1
		monster.take_damage(1000000)
		check(monster.dead, "%s can be beaten" % monster.monster_name)
	evidence["shown"] = shown
	evidence["reached_on_foot"] = reached
	check(reached > 0, "the player can walk from the arrival to monsters")
	world.hp = world.max_hp
	world.portal_cooldown = 0.0
	check(world.dungeon_play.stop().get("ok", false) and world.dungeon_play.state.active.is_empty(), "나가기")
	for frame: int in 10: await process_frame
	check(here() == 4, "and the player is home: Land %d, %s" % [here(), world.hud.message_label.text])

func standing(region: Dictionary) -> Node:
	var until: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < until:
		await process_frame
		world.hp = world.max_hp
		for slot: Dictionary in world.field_population.slots:
			if slot.region.id == region.id and is_instance_valid(slot.monster) and not slot.monster.dead and is_instance_valid(slot.monster.source_m_view): return slot.monster
	return null
