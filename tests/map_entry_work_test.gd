extends SceneTree
## Map-entry work of the field population (field_population.gd): kind
## pre-admission and boss body preparation. Under a loading screen it runs
## whole; a map entered in play spreads the kinds over frames by a per-frame
## budget and queues the boss bodies. Synthetic records and a fake catalog
## only (no original definitions or bank). The records name an explicit empty
## 523 bank setting, so the bodies stay unresolvable ("original tables not
## ready") also when the original 523 pack is installed.
const BOSS = preload("res://scripts/monsters/boss_body_prewarm.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_ENTRY_WORK_FAIL: ", label)

func _script(source: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script

const CATALOG_SOURCE := """extends RefCounted
var admitted_source_identities: Dictionary = {}
var error: String = ""
var calls: int = 0
func project_actor_record(record: Dictionary) -> void:
	calls += 1
	OS.delay_usec(3000)
	admitted_source_identities[str(record.get("source_m_npc_id"))] = true
"""
const SERVICE_SOURCE := """extends RefCounted
var catalog
"""
const WORLD_SOURCE := """extends Node
var patch523_npc_spells
var player: Node2D
var active_map_id: String = "entry_test_map"
"""
const POPULATION_SOURCE := """extends FieldPopulation
func _kind_npc_record(name: String, map_id: String, host_map: String, stats: Dictionary) -> Dictionary:
	if name.begins_with("missing"):
		stats.no_record += 1
		return {}
	var n: int = int(name.trim_prefix("kind"))
	return {"source_m_npc_id": n, "source_m_sprite_id": 5000 + n, "current523_source_bank": {}}
func _preadmit_region(region: Dictionary, at: Vector2) -> bool:
	return true
"""

func _region(id: String, names: Array, mode: String, at: Vector2) -> Dictionary:
	return {"id":id, "monster_types":names, "mode":mode, "max_count":1, "rect":[at.x - 10.0, at.y - 10.0, 20.0, 20.0]}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	BOSS.reset_for_tests()
	var catalog: RefCounted = _script(CATALOG_SOURCE).new()
	var service: RefCounted = _script(SERVICE_SOURCE).new()
	service.catalog = catalog
	var world: Node = _script(WORLD_SOURCE).new()
	world.patch523_npc_spells = service
	world.player = Node2D.new()
	world.add_child(world.player)
	root.add_child(world)
	var population = _script(POPULATION_SOURCE).new()
	population.world = world
	var field := PlayableField.new()
	var spawn: Array = []
	for n: int in range(1, 7): spawn.append(_region("normal%d" % n, ["kind%d" % n], "normal", Vector2(n * 50, 0)))
	spawn.append(_region("boss_far", ["kind30"], "boss", Vector2(9000, 0)))
	spawn.append(_region("boss_near", ["kind20"], "boss", Vector2(300, 0)))
	spawn.append(_region("boss_missing", ["missing40"], "boss", Vector2(100, 0)))
	spawn.append(_region("boss_dup", ["kind20"], "boss", Vector2(5000, 0)))
	field.data = {"map_id":"entry_test_map", "monster_spawn":spawn}
	population.field = field
	# 1. Loading detection: a paused tree under the boot or transition overlay.
	root.add_child(population)
	check(not population._loading_shown(), "in play: no loading screen")
	paused = true
	check(not population._loading_shown(), "a paused tree alone is not a loading screen")
	var overlay := Node.new()
	overlay.add_to_group("twilight_dungeon_loading")
	root.add_child(overlay)
	check(population._loading_shown(), "a paused tree under the transition overlay is loading")
	overlay.remove_from_group("twilight_dungeon_loading")
	overlay.add_to_group("twilight_loading")
	check(population._loading_shown(), "a paused tree under boot Loading is loading")
	overlay.queue_free()
	paused = false
	population.set_process(false)
	# 2. Budgeted (in play): one kind at least per call, then the frame budget.
	var calls: int = 0
	var rounds: int = 0
	var more: bool = true
	while more and rounds < 20:
		rounds += 1
		var stats: Dictionary = population._preadmit_active_kinds(Vector2.INF, 1)
		check(int(stats.projected) == 1 or not bool(stats.more), "a 1 us budget still admits one kind per call")
		more = bool(stats.more)
	check(catalog.calls == 8 and rounds <= 9, "every kind admitted once over %d calls (%d projections)" % [rounds, catalog.calls])
	check(BOSS.counters.is_empty() and population._boss_prewarm_queue.is_empty(), "budgeted calls never build boss bodies")
	var again: Dictionary = population._preadmit_active_kinds()
	check(catalog.calls == 8 and int(again.projected) == 0, "kinds already admitted on this entry are skipped")
	# 3. Boss requests: nearest first, unique, unresolved kinds skipped.
	var requests: Array = population._boss_body_requests()
	var sprites: Array = requests.map(func(request: Dictionary) -> int: return int(request.sprite))
	check(sprites == [5020, 5030], "boss bodies nearest first, once each, unresolved skipped: " + str(sprites))
	check(int(population.last_boss_prewarm.get("requested", -1)) == 2 and int(population.last_boss_prewarm.get("other", -1)) == 2, "the unbudgeted call asked for the boss bodies: " + str(population.last_boss_prewarm))
	check(population._boss_body_requests().size() == 2, "a body whose original tables were not ready is asked again later")
	# The map entry asks twice under the same loading screen (configure, then
	# World.loading_readiness): only the first builds bodies; the second
	# queues them for play (it used to build the next eight under Loading).
	var built_before: Dictionary = BOSS.counters.duplicate()
	population._preadmit_active_kinds()
	check(int(population.last_boss_prewarm.get("requested", -1)) == 2 and int(population.last_boss_prewarm.get("queued", -1)) == 2 and BOSS.counters == built_before, "a second loading call of the same entry queues the bodies: " + str(population.last_boss_prewarm))
	population._boss_prewarm_queue.clear()
	# 4. A map entered in play: kinds over frames, then boss bodies queued.
	population._preadmit_done.clear()
	population._boss_prewarm_done.clear()
	catalog.admitted_source_identities.clear()
	catalog.calls = 0
	population._preadmit_in_play = true
	var steps: int = 0
	while population._preadmit_in_play and steps < 20:
		steps += 1
		population._entry_work_step()
	check(catalog.calls == 8 and not population._preadmit_in_play, "in play the kinds are admitted over %d steps" % steps)
	check(population._boss_prewarm_queue.size() == 2 and int(population.last_boss_prewarm.queued) == 2, "in play the boss bodies are queued, not built")
	check(population._boss_body_requests().is_empty(), "queued bodies are not asked for twice")
	var frames: int = 0
	var off_stride_steps: int = 0
	while not population._boss_prewarm_queue.is_empty() and frames < 8 * population.BOSS_PREWARM_FRAME_STRIDE:
		frames += 1
		var before: int = population._boss_prewarm_queue.size()
		var on_stride: bool = Engine.get_process_frames() % population.BOSS_PREWARM_FRAME_STRIDE == 0
		population._entry_work_step()
		if not on_stride and population._boss_prewarm_queue.size() != before: off_stride_steps += 1
		await process_frame
	check(population._boss_prewarm_queue.is_empty() and off_stride_steps == 0, "queued bodies take one step per %d frames (%d frames)" % [population.BOSS_PREWARM_FRAME_STRIDE, frames])
	population.queue_free()
	world.queue_free()
	BOSS.reset_for_tests()
	print("MAP_ENTRY_WORK_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
