extends SceneTree
## A player spell flight is checked for obstruction on its ground track
## (skill_service._flight_clear), not at its raised release height.
## Found 2026-12-20 on the original terrain: 에너지 볼트 cast beside its
## target spent MP and did no damage, because the flight's raised points
## (release 42 px above the feet) fell on cells beside the caster and the
## sight check there failed, so the flight was retired silently.
## Pack-free: a stub world records the points the sight check receives.
const SERVICE := preload("res://scripts/skills/skill_service.gd")
var checks: int = 0
var failures: Array[String] = []

class StubWorld extends Node:
	var asked: Array = []
	var blocked_rows_above: float = INF
	func _has_line_of_sight_world(a: Vector2, b: Vector2) -> bool:
		asked.append([a, b])
		# Everything north of y = blocked_rows_above is a wall.
		return a.y >= blocked_rows_above and b.y >= blocked_rows_above
	# Flights use the ray check (0x40 half tiles let rays through); the stub
	# has no such tiles, so it answers like the sight check.
	func _has_ray_sight_world(a: Vector2, b: Vector2) -> bool: return _has_line_of_sight_world(a, b)

class StubTarget extends Node2D:
	func combat_hit_position() -> Vector2: return global_position + Vector2(0, -30)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("SPELL_FLIGHT_GROUND_TRACK_FAIL ", label)

func _initialize() -> void:
	var world := StubWorld.new()
	root.add_child(world)
	var target := StubTarget.new()
	root.add_child(target)
	var feet := Vector2(1000, 1000)
	target.global_position = feet + Vector2(10, 0)
	var origin := feet + Vector2(14, -42)
	var service: RefCounted = SERVICE.new()
	service.world = world
	# A wall 10 px north of the caster's feet: the raised flight is above it.
	world.blocked_rows_above = feet.y - 10.0
	var end: Vector2 = target.combat_hit_position()
	var mid: Vector2 = origin.lerp(end, 0.5)
	check(service._flight_clear(origin, mid, origin, feet, weakref(target)), "a flight beside its target is clear on the ground under a wall to the north")
	for pair: Array in world.asked:
		check((pair[0] as Vector2).y >= feet.y - 0.01 and (pair[1] as Vector2).y >= feet.y - 0.01, "the sight check receives ground points, not raised ones: " + str(pair))
	world.asked.clear()
	check(service._flight_clear(mid, end, origin, feet, weakref(target)), "the last leg of the flight is clear")
	check(not world.asked.is_empty() and (world.asked.back()[1] as Vector2).is_equal_approx(target.global_position), "the flight's end maps to the target's feet: " + str(world.asked.back() if not world.asked.is_empty() else []))
	# A real obstruction on the ground still stops the flight.
	world.blocked_rows_above = feet.y + 50.0
	check(not service._flight_clear(origin, mid, origin, feet, weakref(target)), "a wall on the ground track still retires the flight")
	target.free()
	check(not service._flight_clear(origin, mid, origin, feet, weakref(target)), "a freed target has no clear flight")
	print("SPELL_FLIGHT_GROUND_TRACK_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	world.free()
	quit(0 if failures.is_empty() else 1)
