extends SceneTree
## Regression for the Aden arrival stall (2026-10-30). Monsters are kinematic
## bodies; spawning one at the origin and then moving it made the next physics
## step sweep its broadphase box across the whole map (~350,000 collision
## pairs, a multi-minute step). On actual Main with the original 523 pack every
## actor that appears around a hunting field must already be at its spawn point
## in the physics server, offscreen monsters show no name or HP on their first
## frame, and the crowd's collision pairs stay local.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const WANTED := 20
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		print("MONSTER_SPAWN_SYNC FAIL: " + message)
	return ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if PRESENCE.absent(self,"MONSTER_SPAWN_SYNC_RESULT","original monsters on actual Main"): return
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	check(QA.enter_game(world), "actual Main map entry")
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -10000
	world.player.auto_enabled = false
	# The hunting territory with the most slots.
	var by_rect: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		var rect: Variant = slot.region.get("source_rect")
		if rect is Rect2i and (rect as Rect2i).get_area() < 6000: by_rect[rect] = int(by_rect.get(rect,0)) + 1
	var busiest := Rect2i()
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest,0)): busiest = rect
	check(busiest.has_area(), "a hunting territory with slots")
	# Arrive from inside a physics callback, the exact ordering that exposed it.
	await physics_frame
	world.player.global_position = world.field_map.cell_to_world(busiest.get_center() - world.field_map.coordinates.origin)
	var known: Dictionary = {}
	var unsynced: int = 0
	var labelled: int = 0
	var pairs: int = 0
	var waited: int = 0
	while waited < 900 and (known.size() < WANTED or waited < 300):
		await process_frame
		waited += 1
		world.hp = world._effective_max_hp()
		for node: Node in world.monsters_root.get_children():
			if not node is TwilightMonster or known.has(node.get_instance_id()) or (node as TwilightMonster).dead: continue
			var monster: TwilightMonster = node as TwilightMonster
			known[monster.get_instance_id()] = true
			var server: Transform2D = PhysicsServer2D.body_get_state(monster.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM)
			if server.origin.distance_to(monster.global_position) > 1000.0: unsynced += 1
			# An AI user keeps its name at any distance (ai_user_actor.gd).
			if not monster.has_meta("is_player_combatant") and monster.global_position.distance_to(world.player.global_position) > monster.OVERHEAD_UI_DISTANCE and (monster.name_label.visible or monster.hp_bar.visible): labelled += 1
		pairs = maxi(pairs, int(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)))
	check(known.size() >= WANTED, "the territory filled (%d actors)" % known.size())
	check(unsynced == 0, "%d spawned actors far from their spawn point in the physics server" % unsynced)
	check(labelled == 0, "%d offscreen monsters show overhead UI on their first frame" % labelled)
	check(pairs < known.size() * 20, "collision pairs stay local after arrival (%d for %d actors)" % [pairs, known.size()])
	print("MONSTER_SPAWN_SYNC_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "actors":known.size(), "pairs":pairs}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
