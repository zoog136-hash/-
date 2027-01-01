extends SceneTree
## Current523 field spawns: per-frame time budget, rest frames after a heavy
## (cold) setup, and every deferred slot still spawns later.
##   godot --headless --path <repo> --script res://tests/current523_spawn_frame_budget_test.gd
const POPULATION = preload("res://scripts/maps/current523_source_population.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CURRENT523_SPAWN_FRAME_BUDGET_FAIL: " + label)

class Standing extends Node:
	var dead: bool = false

## Replaces the real spawn pipeline with a fixed busy cost per call.
class FakePopulation extends POPULATION:
	var cost_usec: int = 0
	var spawned: Array[int] = []
	var ever: Dictionary = {}
	var defer_view: bool = false
	var stands: bool = false
	func _zone_active(_region: Dictionary) -> bool: return true
	func _spawn_slot_measured(slot: Dictionary) -> void:
		if defer_view:
			# What a bank build continued over attempts leaves behind.
			slot.patch523_spawn_hold = "current523_view_deferred"
			slot.remaining = INF
			return
		var until: int = Time.get_ticks_usec() + cost_usec
		while Time.get_ticks_usec() < until: pass
		spawned.append(int(slot.slot_id))
		if stands: slot.monster = Standing.new()
		ever[int(slot.slot_id)] = true

class FakeWorld extends Node:
	var monsters_root: Node = Node.new()

func _slots(population: FakePopulation, count: int) -> Array[Dictionary]:
	var key: String = "lineagem_base508:npc:1:spawn:2:territory:3"
	population.records[key] = {"source_m_current523_final": true}
	var result: Array[Dictionary] = []
	for index: int in count:
		result.append({"region": {"monster_types": [key]}, "slot_id": index, "monster": null, "remaining": 0.0})
	return result

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var population := FakePopulation.new()
	var world := FakeWorld.new()
	population.world = world
	# State right after configure(): the map's first fill is not paced.
	population._fill_remaining = POPULATION.FILL_SECONDS
	population._spawn_tokens = POPULATION.STEADY_SPAWN_BURST
	var slots: Array[Dictionary] = _slots(population, 6)
	await process_frame
	# Cheap spawns: the count cap (2) still applies.
	population.cost_usec = 500
	for slot: Dictionary in slots.slice(0, 3): population._spawn_slot(slot)
	check(population.spawned == [0, 1], "two cheap spawns per frame: %s" % [population.spawned])
	check(slots[2].has("budget_deferred") and float(slots[2].remaining) > 0.0, "the third waits for a later frame")
	check(population._retry.size() == 1 and population._retry[0] == slots[2] and slots[2].get("retry_queued") == true, "the deferred slot is queued for the next frames")
	population._queue_retry(slots[2])
	check(population._retry.size() == 1, "a slot is queued once")
	check(is_equal_approx(population._spawn_retry_delay(slots[2]), 0.2) and not slots[2].has("budget_deferred"), "a budget deferral retries in 0.2 s without failure backoff")
	check(int(slots[2].get("spawn_failures", 0)) == 0, "a budget deferral is not a spawn failure")
	await process_frame
	population.field = PlayableField.new()
	population._drain_retry()
	check(population.spawned == [0, 1, 2] and population._retry.is_empty() and not slots[2].has("retry_queued"), "the queued slot spawns on the next frame: %s" % [population.spawned])
	await process_frame
	# A spawn over the frame budget ends this frame's spawning.
	population.spawned.clear()
	population.cost_usec = POPULATION.FRAME_BUDGET_USEC + 2000
	slots[2].monster = null
	population._spawn_slot(slots[2])
	population._spawn_slot(slots[3])
	check(population.spawned == [2], "no second spawn after the frame budget is spent: %s" % [population.spawned])
	await process_frame
	# A heavy spawn rests the next HEAVY_REST_FRAMES frames.
	population.spawned.clear()
	population.cost_usec = POPULATION.HEAVY_SPAWN_USEC + 5000
	population._spawn_slot(slots[3])
	check(population.spawned == [3], "the heavy spawn itself runs")
	population.cost_usec = 200
	for frame: int in POPULATION.HEAVY_REST_FRAMES:
		await process_frame
		population._spawn_slot(slots[4])
	check(population.spawned == [3], "no spawn in the rest frames after a heavy setup: %s" % [population.spawned])
	await process_frame
	population._spawn_slot(slots[4])
	population._spawn_slot(slots[5])
	check(population.spawned == [3, 4, 5], "spawning resumes after the rest frames: %s" % [population.spawned])
	# Every slot was eventually spawned: deferral delays, never drops.
	var ids: Array = population.ever.keys()
	ids.sort()
	check(ids == [0, 1, 2, 3, 4, 5], "all six slots spawned: %s" % [ids])
	# After the first fill, queued retries share the steady respawn pace.
	await process_frame
	population.spawned.clear()
	population._fill_remaining = 0.0
	population._spawn_tokens = 1.0
	for slot: Dictionary in population._retry: slot.erase("retry_queued")
	population._retry.clear()
	slots[0].monster = null
	slots[1].monster = null
	population._queue_retry(slots[0])
	population._queue_retry(slots[1])
	population._drain_retry()
	check(population.spawned == [0] and population._retry.size() == 1 and population._retry[0] == slots[1] and slots[1].get("retry_queued") == true, "a retry without a respawn token waits at the front of the queue: %s" % [population.spawned])
	await process_frame
	population._spawn_tokens = 1.0
	population._drain_retry()
	check(population.spawned == [0, 1] and population._retry.is_empty(), "it spawns once a token is available: %s" % [population.spawned])
	# A bank build that meets the build pace on its next attempt leaves the
	# queue; the slot must still come back (it stayed at INF: empty for good).
	await process_frame
	population.spawned.clear()
	population.defer_view = true
	population._build_tokens = 1.0
	population._build_clock_usec = Time.get_ticks_usec()
	population._spawn_slot(slots[2])
	check(is_finite(float(slots[2].remaining)) and slots[2].get("retry_queued") == true and not slots[2].has("patch523_spawn_hold"), "a continued bank build is a short wait, not a hold")
	await process_frame
	population.defer_view = false
	population._build_tokens = 0.0
	population._build_clock_usec = Time.get_ticks_usec()
	population._spawn_tokens = 1.0
	population._drain_retry()
	check(population.spawned.is_empty() and population._retry.is_empty() and is_finite(float(slots[2].remaining)), "without a build token the ordinary sweep takes the slot back: %s" % [slots[2].remaining])
	# The ordinary sweep places a deferred slot before the queue looks at it
	# again, and the monster is beaten at once: the entry left in the queue must
	# not bring it back past its respawn time (a beaten boss of the laboratory
	# came back beside the last one).
	population._fill_remaining = POPULATION.FILL_SECONDS
	population.stands = true
	population.cost_usec = 0
	for again: bool in [false, true]:
		for slot: Dictionary in population._retry: slot.erase("retry_queued")
		population._retry.clear()
		await process_frame
		await process_frame
		population.spawned.clear()
		for index: int in [0, 1]:
			slots[index].monster = null
			population._spawn_slot(slots[index])
		slots[3].monster = null
		population._spawn_slot(slots[3])
		check(population.spawned == [0, 1] and population._retry.size() == 1, "the third slot is deferred: %s" % [population.spawned])
		await process_frame
		population._spawn_slot(slots[3])
		check(population.spawned == [0, 1, 3], "the sweep places it: %s" % [population.spawned])
		var beaten: Node = slots[3].monster
		slots[3].monster = null
		slots[3].remaining = INF
		beaten.free()
		# A deferral of its next life still counts, once.
		if again: population._queue_retry(slots[3])
		await process_frame
		population._drain_retry()
		await process_frame
		population._drain_retry()
		check(population.spawned == ([0, 1, 3, 3] if again else [0, 1, 3]), ("a new deferral places it once" if again else "an old entry does not bring it back") + ": %s" % [population.spawned])
		check(population._retry.is_empty() and not slots[3].has("retry_queued"), "the queue is empty again")
		for slot: Dictionary in slots:
			if is_instance_valid(slot.monster): slot.monster.free()
			slot.monster = null
	population.field = null
	population._retry.clear()
	population.free()
	world.monsters_root.free()
	world.free()
	print("CURRENT523_SPAWN_FRAME_BUDGET_RESULT " + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
