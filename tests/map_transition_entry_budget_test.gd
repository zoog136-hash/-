extends SceneTree
## Map entry work during a transition whose cover is not shown
## (world._run_teleport_preparation: the 523 map teleport and same-Land
## jumps keep the departing view on screen while the tree is paused). The
## phone (523.1250) froze those arrival frames: boss.prewarm_entry 1.2-1.8 s
## inside 6.6-9.5 s teleport frames, all under the "loading" budgets. Such an
## entry now admits its kinds after the arrival by the per-frame budget and
## queues the boss bodies; a shown cover (boot Loading, dungeon/map loading)
## keeps the whole warm-up under it. Also: boss requests reuse the kind
## records resolved by pre-admission, skip a boss that is already alive and
## skip bodies a previous entry finished.
## Synthetic records and a fake catalog (3 ms per kind projection) only.
## The records name an explicit empty 523 bank setting (bodies stay
## unresolvable even with the original pack installed), sprite ids are
## outside the original bank (990000+), and the boss sections start from
## cleared warm-up results, so an installed pack (whose selection would
## finish a body, which the memo then correctly skips) changes nothing here.
const BOSS = preload("res://scripts/monsters/boss_body_prewarm.gd")
const PROJECT_USEC: int = 3000
var checks: int = 0
var failures: Array[String] = []
var timing: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_TRANSITION_ENTRY_BUDGET_FAIL: ", label)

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
	OS.delay_usec(%d)
	admitted_source_identities[str(record.get("source_m_npc_id"))] = true
""" % PROJECT_USEC
const SERVICE_SOURCE := """extends RefCounted
var catalog
"""
const WORLD_SOURCE := """extends Node
var patch523_npc_spells
var player: Node2D
var monster_db: Array = []
var active_map_id: String = "transition_test_map"
"""
const ACTOR_SOURCE := """extends Node2D
var dead: bool = false
"""
const POPULATION_SOURCE := """extends FieldPopulation
var resolved: Dictionary = {}
func _kind_npc_record(name: String, map_id: String, host_map: String, stats: Dictionary) -> Dictionary:
	resolved[name] = int(resolved.get(name, 0)) + 1
	if name.begins_with("missing"):
		stats.no_record += 1
		return {}
	var n: int = int(name.trim_prefix("kind"))
	return {"source_m_npc_id": n, "source_m_sprite_id": 990000 + n, "current523_source_bank": {}}
func _preadmit_region(region: Dictionary, at: Vector2) -> bool:
	return true
"""

func _region(id: String, names: Array, mode: String, at: Vector2) -> Dictionary:
	return {"id":id, "monster_types":names, "mode":mode, "max_count":0, "rect":[at.x - 10.0, at.y - 10.0, 20.0, 20.0]}

func _field(map_id: String) -> PlayableField:
	var field := PlayableField.new()
	var spawn: Array = []
	for n: int in range(1, 13): spawn.append(_region("normal%d" % n, ["kind%d" % n], "normal", Vector2(n * 50, 0)))
	spawn.append(_region("boss_far", ["kind30"], "boss", Vector2(9000, 0)))
	spawn.append(_region("boss_near", ["kind20"], "boss", Vector2(300, 0)))
	spawn.append(_region("boss_missing", ["missing40"], "boss", Vector2(100, 0)))
	field.data = {"map_id":map_id, "monster_spawn":spawn}
	return field

func _initialize() -> void:
	call_deferred("run")

## Configures `population` on a fresh field under `cover` (null: none) and
## returns {configure_usec, frames, max_step_usec, total_step_usec}.
func _enter(population: Node, world: Node, catalog: RefCounted, cover: Node, map_id: String) -> Dictionary:
	catalog.admitted_source_identities.clear()
	catalog.calls = 0
	paused = cover != null
	if cover != null: root.add_child(cover)
	var started: int = Time.get_ticks_usec()
	population.configure(world, _field(map_id))
	var result: Dictionary = {"configure_usec": Time.get_ticks_usec() - started, "projected_in_configure": catalog.calls}
	population.set_process(false)
	if cover != null:
		root.remove_child(cover)
		cover.free()
	paused = false
	# The destination is shown; the rest follows frame by frame.
	var frames: int = 0
	var max_step: int = 0
	var total: int = 0
	while bool(population.get("_preadmit_in_play")) and frames < 100:
		frames += 1
		var step: int = Time.get_ticks_usec()
		population._entry_work_step()
		var spent: int = Time.get_ticks_usec() - step
		max_step = maxi(max_step, spent)
		total += spent
	result.merge({"frames": frames, "max_step_usec": max_step, "total_step_usec": total, "projected": catalog.calls})
	return result

## Warm-up results and the population's session memo of finished bodies.
func _reset_warm(population: Node) -> void:
	BOSS.reset_for_tests()
	population._boss_warm_memo.clear()
	population._boss_kind_cache.clear()
	population._boss_prewarm_done.clear()

func _cover(visible: bool) -> Control:
	var cover := Control.new()
	cover.add_to_group("twilight_dungeon_loading")
	cover.visible = visible
	return cover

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
	root.add_child(population)
	population.set_process(false)
	var kinds: int = 14
	# 1. A shown cover keeps the whole entry under it (unchanged).
	var shown: Dictionary = _enter(population, world, catalog, _cover(true), "map_a")
	timing["shown_cover"] = shown
	check(int(shown.projected_in_configure) == kinds and int(shown.frames) == 0, "a shown cover admits every kind under it: " + str(shown))
	check(int(population.last_boss_prewarm.get("requested", -1)) == 2, "a shown cover asks for the boss bodies under it: " + str(population.last_boss_prewarm))
	_reset_warm(population)
	# 2. A transition without a shown cover: the arrival frame admits nothing;
	# the kinds follow by the per-frame budget, then the bodies are queued.
	var hidden: Dictionary = _enter(population, world, catalog, _cover(false), "map_b")
	timing["hidden_cover"] = hidden
	check(int(hidden.projected_in_configure) == 0, "a hidden cover leaves the kinds out of the arrival frame: " + str(hidden))
	check(int(hidden.projected) == kinds and int(hidden.frames) >= 2, "the kinds are admitted over frames after the arrival: " + str(hidden))
	check(int(hidden.max_step_usec) < population.PREADMIT_FRAME_USEC + 3 * PROJECT_USEC, "each frame stays near the per-frame budget: " + str(hidden))
	check(population._boss_prewarm_queue.size() == 2 and int(population.last_boss_prewarm.get("queued", -1)) == 2, "the boss bodies are queued for play: " + str(population.last_boss_prewarm))
	population._boss_prewarm_queue.clear()
	# 3. No cover at all (entered in play): unchanged, also spread.
	var in_play: Dictionary = _enter(population, world, catalog, null, "map_c")
	check(int(in_play.projected_in_configure) == 0 and int(in_play.projected) == kinds, "entered in play: spread as before: " + str(in_play))
	population._boss_prewarm_queue.clear()
	# 4. A same-Land jump: left to play only without a shown cover.
	paused = true
	var cover: Control = _cover(false)
	root.add_child(cover)
	population._preadmit_in_play = false
	check(population.defer_jump_entry_work() and population._preadmit_in_play, "a jump without a shown cover is left to play")
	cover.visible = true
	population._preadmit_in_play = false
	check(not population.defer_jump_entry_work() and not population._preadmit_in_play, "a jump under a shown cover admits under it")
	root.remove_child(cover)
	cover.free()
	paused = false
	_reset_warm(population)
	# 5. Boss requests reuse the records pre-admission resolved.
	population._boss_prewarm_done.clear()
	population.resolved.clear()
	var requests: Array = population._boss_body_requests()
	check(requests.map(func(r: Dictionary) -> int: return int(r.sprite)) == [990020, 990030], "boss bodies nearest first: " + str(requests))
	check(not population.resolved.has("kind20") and not population.resolved.has("kind30") and population.resolved.has("missing40"), "admitted boss kinds are not resolved twice: " + str(population.resolved))
	# ... and a later entry of the same map reuses a boss kind resolved before.
	population._kind_bound.clear()
	population._boss_prewarm_done.clear()
	population.resolved.clear()
	check(population._boss_body_requests().size() == 2 and int(population.resolved.get("kind20", 0)) == 1, "a boss kind is resolved once: " + str(population.resolved))
	population._boss_prewarm_done.clear()
	population.resolved.clear()
	check(population._boss_body_requests().size() == 2 and not population.resolved.has("kind20") and not population.resolved.has("kind30"), "re-entering reuses the boss kind records: " + str(population.resolved))
	population.records["kind20"] = {"name": "kind20", "changed": true}
	population._boss_prewarm_done.clear()
	check(population._boss_body_requests().size() == 2 and int(population.resolved.get("kind20", 0)) == 1, "a changed base record is resolved again")
	population.records.erase("kind20")
	# 6. A boss alive in its slot already holds its body.
	var actor: Node2D = _script(ACTOR_SOURCE).new()
	root.add_child(actor)
	var near: Dictionary = population.field.data.monster_spawn[13]
	population.slots.append({"region":near, "index":0, "slot_id":0, "monster":actor, "remaining":0.0, "has_spawned":true})
	check(population._boss_body_requests().map(func(r: Dictionary) -> int: return int(r.sprite)) == [990030], "a live boss is not prepared again")
	actor.dead = true
	check(population._boss_body_requests().size() == 2, "a dead boss's body is prepared again")
	population.slots.clear()
	actor.queue_free()
	# 7. A body a previous entry finished is not selected again.
	BOSS.results["finished"] = "cooked"
	population._boss_memo_keep({"sprite":990030, "context":{"source_m_npc_id": 30, "source_m_sprite_id": 990030, "current523_source_bank": {}}}, "cooked")
	population._boss_memo_keep({"sprite":990020, "context":{"source_m_npc_id": 20, "source_m_sprite_id": 990020, "current523_source_bank": {}}}, "left_to_spawn")
	check(population._boss_body_requests().map(func(r: Dictionary) -> int: return int(r.sprite)) == [990020], "a finished body is skipped, an unfinished one asked again")
	BOSS.reset_for_tests()
	population._boss_prewarm_done.clear()
	check(population._boss_body_requests().size() == 2, "the memo follows a reset of the warm-up results")
	population.queue_free()
	world.queue_free()
	BOSS.reset_for_tests()
	print("MAP_TRANSITION_ENTRY_BUDGET_TIMING ", JSON.stringify(timing))
	print("MAP_TRANSITION_ENTRY_BUDGET_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
