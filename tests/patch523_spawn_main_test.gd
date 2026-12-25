extends SceneTree
## Actual Main/Monster generation rejection. No original M pixel/placement claim.
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var failures: Array[String] = []
var checks: int = 0
var death_signals: int = 0

## The class the original field runs.
class ProbePopulation extends Current523SourcePopulation:
	var existing_point: Vector2
	func _spawn_point(_region: Dictionary) -> Vector2: return existing_point

class SummonFloorFixture extends PlayableField:
	func walkable(_point: Vector2) -> bool: return true
	func point_clear(_point: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_point: Vector2) -> bool: return false

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("PATCH523_MAIN_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

## Its own hunting ground: the live field fills only the places near the player.
func go_to_monsters(world: TwilightWorld) -> bool:
	var field: Object = world.field_map
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode", "normal")) == "boss": continue
		var box: Variant = slot.region.get("source_rect", [])
		var middle: Vector2 = Vector2(box.get_center()) if box is Rect2i or box is Rect2 else Vector2(box[0] + box[2] / 2, box[1] + box[3] / 2) if box is Array and box.size() == 4 else Vector2.INF
		if not middle.is_finite(): continue
		var landing: Dictionary = field.nearest_clear_point(field.coordinates.to_world(middle), 32, func(p: Vector2) -> bool: return not field.is_safe(p))
		if not landing.get("ok", false) or not await world.prepare_map_point(landing.position): continue
		world.player.global_position = landing.position
		var deadline: int = Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < deadline:
			await process_frame
			if live(world) != null: return true
	return false

func live(world: TwilightWorld) -> TwilightMonster:
	for slot: Dictionary in world.field_population.slots:
		var actor: Variant = slot.get("monster")
		if is_instance_valid(actor) and not actor.dead and str(slot.region.get("mode", "normal")) != "boss": return actor
	return null

func run() -> void:
	if not PRESENCE.definitions():
		print("PATCH523_SPAWN_MAIN_RESULT ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures}, false, "the original Aden field and its spawn rows on actual Main")))
		quit(0)
		return
	root.size = Vector2i(1280,720)
	var options: Dictionary = POLICY.settings()
	check(options.enabled, "explicit latest-definition policy requested")
	var links = LINKS.new()
	check(links.load_land(options.root, 4, "Aden/", options.sha), "actual523 Aden definitions")
	if not links.loaded: quit(1); return
	var scene = load("res://Main.tscn") as PackedScene
	check(scene != null, "actual Main loads")
	if scene == null: quit(1); return
	var world: TwilightWorld = scene.instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual class confirmation and current map startup")
	await QA.wait_for_aden_source(self, world)
	world.player.set_physics_process(false)
	check(world.current523_aden_source_active() and world.field_population is Current523SourcePopulation, "the original Aden field is running")
	check(await go_to_monsters(world), "the field creates its own actors around the player")
	var positive: TwilightMonster = live(world)
	if positive == null: finish(world); return
	var admitted: Dictionary = positive.get_meta("patch523_spawn_admission", {})
	check(int(admitted.get("is_spawn", 0)) == 1 and int(admitted.get("npc_id", 0)) == positive.source_m_npc_id and positive.source_m_npc_id > 0, "a live actor stands on an admitted original row")
	world.set_process(false)
	world.field_population.set_process(false)
	world.original_population.set_process(false)
	for actor: Node in world.monsters_root.get_children(): actor.set_physics_process(false)
	check(world._save_game(true) == OK, "actual isolated baseline save")
	var save_path: String = world.save_path()
	var save_sha: String = FileAccess.get_sha256(save_path)
	var boss_state: String = JSON.stringify(world.field_population.export_state())
	var gold: int = world.gold
	var inventory: String = JSON.stringify(world.inventory)
	var region: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		if is_same(slot.get("monster"), positive): region = slot.region.duplicate(true); break
	check(not region.is_empty(), "its place in the field")
	positive.died.connect(func(_actor: TwilightMonster) -> void: death_signals += 1)
	# A rejection probe built from an actual explicitly disabled523 definition.
	# The host contract here is test-only; no production encounter is added.
	var disabled_view: Dictionary = {}
	var relation: Dictionary = {}
	for view: Dictionary in links.shard.spawn_views:
		if view.get("IsSpawn") != 0: continue
		for row: Dictionary in links.shard.spawn_relations:
			if row.NpcSpawnPackID == view.NpcSpawnPackID: disabled_view = view; relation = row; break
		if not disabled_view.is_empty(): break
	check(not disabled_view.is_empty(), "actual IsSpawn0 with explicit Territory found")
	if disabled_view.is_empty() or region.is_empty(): finish(world); return
	var npc: Dictionary = links.npcs[int(disabled_view.NpcClassID)]
	var key: String = "lineagem_base508:npc:%d:spawn:%d:territory:%d" % [int(npc.ID), int(disabled_view.ID), int(relation.ID)]
	var disabled: Dictionary = {"source": "lineagem_base508", "sourceId": key, "source_m_npc_id": npc.ID, "source_m_sprite_id": npc.Sprite,
		"source_m_spawn_view_id": disabled_view.ID, "source_m_territory_link_id": relation.ID, "source_m_host_placement": "TEST_ONLY_REJECTION_PROBE; NO_PRODUCTION_PLACEMENT",
		"source_m_catalog_key": key, "source_m_runtime_host_map": str(world.field_map.data.map_id), "catalog_only": false, "source_m_current523_final": true,
		"source_m_context": {"land": links.land, "spawn_view": disabled_view, "territory_link": relation, "territory": links.territories[int(relation.TerritoriesID)], "npc": npc}}
	var probe := ProbePopulation.new()
	root.add_child(probe); probe.set_process(false)
	probe.world = world; probe.field = world.field_map; probe.existing_point = world.player.global_position
	region.monster_types = ["patch523_rejection_fixture"]
	probe.records = {"patch523_rejection_fixture": disabled}
	var slot: Dictionary = {"region": region, "index": 0, "slot_id": 0, "monster": null, "remaining": 0.0, "has_spawned": false}
	probe.slots = [slot]
	probe._fill_remaining = 60.0 # the first fill of a field: no respawn token is waited for
	var before: int = world.monsters_root.get_child_count()
	await process_frame # one frame, one share of spawn work
	probe._spawn_slot(slot)
	check(slot.get("patch523_spawn_hold") == "patch523_is_spawn_0" and slot.monster == null and is_inf(float(slot.remaining)), "real population rejects before creating node")
	check(world.monsters_root.get_child_count() == before, "pre-node hold creates no actor")
	var boss_slot: Dictionary = slot.duplicate(true)
	boss_slot.region.mode = "boss"; boss_slot.region.boss_id = "patch523_rejection_fixture"
	var probe_bosses: String = JSON.stringify(probe.boss_director.states)
	await process_frame # one frame, one share of spawn work
	probe._spawn_slot(boss_slot)
	check(boss_slot.get("patch523_spawn_hold") == "patch523_is_spawn_0" and JSON.stringify(probe.boss_director.states) == probe_bosses, "rejected boss restores original director state")
	for delay: float in [0.0, 3600.0]:
		var delayed: Dictionary = boss_slot.duplicate(true)
		delayed.region.initial_delay = delay
		probe.existing_point = Vector2.INF
		await process_frame # one frame, one share of spawn work
		probe._spawn_slot(delayed)
		check(delayed.get("patch523_spawn_hold") == "patch523_is_spawn_0" and JSON.stringify(probe.boss_director.states) == probe_bosses, "held delayed/no-floor boss never initializes state")
	probe.existing_point = world.player.global_position
	# Re-run the normal respawn update and queued initializer paths. Both must
	# retain an immutable hold rather than replace it with a retry countdown.
	slot.remaining = 0.0; probe.wake_clock = 0.0
	await process_frame
	probe._process(0.1)
	check(is_inf(float(slot.remaining)) and slot.monster == null, "normal respawn keeps definition hold")
	slot.remaining = 0.0
	probe.pending_initial_spawns = [slot]
	await process_frame
	probe._drain_initial_spawns()
	check(is_inf(float(slot.remaining)) and probe.pending_initial_spawns.is_empty(), "queued initial spawn keeps hold")
	# Exercise the real summon helper, isolating floor sampling in a named test
	# fixture. This checks rejection/lifecycle, not original physical placement.
	probe.field = SummonFloorFixture.new()
	probe.summon_for(positive)
	var rejected_summons: int = 0
	for actor: Node in world.monsters_root.get_children():
		if actor.is_queued_for_deletion() and actor.get_meta("patch523_spawn_hold", "") == "patch523_is_spawn_0": rejected_summons += 1
	check(rejected_summons == 2 and probe.summons.is_empty(), "actual summon helper records no rejected actors")
	check(not positive.setup(disabled, world.player, world, null), "direct/pooled real Monster setup rejects")
	check(positive.is_queued_for_deletion() and positive.dead and not positive.visible and not positive.is_physics_processing(), "rejected pooled actor hidden/stopped/disposed")
	check(positive.collision_layer == 0 and positive.collision_mask == 0 and not positive.input_pickable, "rejected actor cannot collide or be selected")
	check(positive.drop_items.is_empty() and positive.source_m_npc_id == -1 and positive.loot_source_identity.is_empty(), "prior actor loot/native identity cleared")
	probe.queue_free()
	await process_frame
	check(death_signals == 0 and world.gold == gold and JSON.stringify(world.inventory) == inventory, "no death/reward/inventory side effect")
	check(JSON.stringify(world.field_population.export_state()) == boss_state, "original boss state preserved")
	check(FileAccess.get_sha256(save_path) == save_sha, "existing save bytes preserved")
	finish(world)

func finish(world: Node) -> void:
	world.queue_free()
	await process_frame
	print("PATCH523_SPAWN_MAIN_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "scope": "ACTUAL_MAIN_AND_MONSTER_REJECTION; SUMMON_FLOOR_IS_TEST_FIXTURE; ORIGINAL_M_PIXELS_NOT_TESTED"}))
	quit(0 if failures.is_empty() else 1)
