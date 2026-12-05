extends SceneTree

const FLIGHTS = preload("res://scripts/animation/combat_flights.gd")
var callbacks: int = 0
var failures: int = 0
var failure_details: Array[String] = []
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		failure_details.append(label)
		print("FLIGHT FAIL: " + label)

func _run() -> void:
	var manager: TwilightCombatFlights = FLIGHTS.new()
	var target: Node2D = Node2D.new()
	root.add_child(manager)
	root.add_child(target)
	await process_frame
	for i: int in range(256):
		manager.launch(Vector2(0, -24), target, "magic", func() -> void: callbacks += 1)
	manager._physics_process(0.02)
	check(callbacks == 256, "visual budget dropped real damage callbacks")
	check(manager.available.size() == 128 and manager.flights.is_empty(), "flight pool exceeds limit")
	check(not manager.is_physics_processing(), "empty flight system remains active")
	callbacks = 0
	for i: int in range(3):
		manager.launch(Vector2(0, -24), target, "magic", func() -> void:
			callbacks += 1
			manager.clear()
		)
	manager._physics_process(0.02)
	check(callbacks == 1 and manager.flights.is_empty(), "respawn/map-clear reentrancy ran stale callback")
	var visual_hits: Array[Vector2] = []
	var impacts := {"visual_impact": func(point: Vector2) -> void: visual_hits.append(point)}
	var hit_at := Vector2(0,-24)
	manager.launch(hit_at,target,"magic",func() -> void: callbacks += 1,1100.0,0.0,impacts)
	manager.clear()
	check(visual_hits.is_empty(), "retiring a cancelled shot at its target does not play an arrival effect")
	manager.launch(hit_at,target,"magic",func() -> void: callbacks += 1,1100.0,0.0,impacts)
	manager._physics_process(0.02)
	check(visual_hits == [hit_at] and callbacks == 2, "a real arrival plays exactly one visual and gameplay impact")

	var observed := {"steps":0,"removed":0}
	var blocked := {
		"obstruction": func(_from: Vector2, to: Vector2) -> bool: return to.x < -20.0,
		"visual_step": func(_flight: Dictionary) -> bool:
			observed.steps += 1
			return true,
		"visual_end": func() -> void: observed.removed += 1,
		"visual_impact": impacts.visual_impact
	}
	manager.launch(Vector2(-52,-24),target,"ranged",func() -> void: callbacks += 1,1100.0,0.0,blocked)
	for step: int in 3:
		manager._physics_process(0.01)
	check(observed == {"steps":2,"removed":1} and callbacks == 2 and visual_hits == [hit_at] and manager.flights.is_empty(),
		"a wall retires the visual once and suppresses both the impact visual and damage callback")
	manager.queue_free()
	target.queue_free()
	await process_frame
	print("FLIGHT_LIFECYCLE_RESULT ",JSON.stringify({"failures":failure_details,"logical_hits":256,"visual_cap":64,"reuse_cap":128}))
	if failures == 0: print("FLIGHT_LIFECYCLE_OK logical_hits=256 visual_cap=64 reuse_cap=128")
	quit(0 if failures == 0 else 1)
