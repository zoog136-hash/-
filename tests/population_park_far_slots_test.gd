extends SceneTree
## Expired, empty, non-boss slots outside their zone wait off the 0.4 s wake
## sweep and return when the player's park key reaches them. A 523 field has
## ~6,300 such slots (diag: _zone_active 6,268 calls per wake, ~60 ms on the
## phone). Synthetic slots, no private pack.
const BASE = preload("res://scripts/maps/field_population.gd")
const SOURCE = preload("res://scripts/maps/source_population.gd")
var checks: int = 0
var failures: Array[String] = []

class Parking extends "res://scripts/maps/field_population.gd":
	var near: Variant = null
	func _park_keys(region: Dictionary) -> Array: return region.get("keys", [])
	func _near_park_key() -> Variant: return near

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("POPULATION_PARK_FAR_SLOTS_FAIL: ", label)

func _ids(list: Array) -> Array:
	return list.map(func(slot: Dictionary) -> int: return int(slot.slot_id))

func _initialize() -> void:
	var pop := Parking.new()
	for index: int in 6:
		var keys: Array = [Vector2i(index % 3, 0)]
		pop.slots.append({"region": {"mode": "boss" if index == 5 else "normal", "keys": keys}, "slot_id": index, "monster": null, "remaining": 2.0 if index == 4 else 0.0})
	check(_ids(pop._wake_list()) == [0, 1, 2, 3, 4, 5], "nothing is parked before a wake")
	pop._park(pop.slots.duplicate())
	check(_ids(pop._wake_list()) == [4, 5], "expired empty slots park; a running timer stays on the sweep")
	check(pop.parked_count() == 4, "four slots wait off the sweep")
	pop.near = Vector2i(1, 0)
	pop._unpark_near()
	check(_ids(pop._wake_list()) == [1, 4, 5], "the player's key returns its slots in slot order")
	pop.near = Vector2i(0, 0)
	pop._unpark_near()
	check(_ids(pop._wake_list()) == [0, 1, 3, 4, 5], "another key returns its slots too")
	var plain := BASE.new()
	plain.slots.append({"region": {"mode": "normal"}, "slot_id": 0, "monster": null, "remaining": 0.0})
	plain._park(plain.slots.duplicate())
	check(plain.parked_count() == 0 and plain._wake_list().size() == 1, "a map without park keys keeps its full sweep")
	pop._reset_parking()
	check(pop.parked_count() == 0 and pop._wake_list().size() == 6, "a new field starts unparked")
	# Every zone that contains the player has the player's key (source_spawn_active grows the rect by 40).
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var covered: bool = true
	for trial: int in 4000:
		var rect := Rect2i(random.randi_range(-300, 3000), random.randi_range(-300, 3000), random.randi_range(1, 200), random.randi_range(1, 200))
		var grown: Rect2 = Rect2(Vector2(rect.position), Vector2(rect.size)).grow(40)
		var point := Vector2(random.randf_range(grown.position.x, grown.end.x), random.randf_range(grown.position.y, grown.end.y))
		if grown.has_point(point) and not SOURCE.park_keys_for(rect).has(SOURCE.park_key_for(point)):
			covered = false
			break
	check(covered, "a zone's keys always include the cell of any player point inside the zone")
	var source: String = FileAccess.get_file_as_string("res://scripts/maps/field_population.gd")
	check(source.contains("for slot: Dictionary in _wake_list():") and source.contains("_unpark_near()") and source.contains("_park(to_park)"), "the wake sweeps the unparked slots")
	pop.free()
	plain.free()
	print("POPULATION_PARK_FAR_SLOTS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
