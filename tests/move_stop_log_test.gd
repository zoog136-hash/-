extends SceneTree
## Held move input that stops for 0.3 s is written to the performance report
## as "move_stops" (scripts/diag/move_stop_log.gd): where, which way, and what
## stood there. A walk, a detour and a standing player write nothing. No pack.
const FIELD = preload("res://scripts/maps/current523_aden_source_field.gd")
const BODY_PROFILE = preload("res://scripts/maps/source_body_profile.gd")
const LOG = preload("res://scripts/diag/move_stop_log.gd")
const REPORT = preload("res://scripts/boot/performance_report_session.gd")

class TestField extends FIELD:
	var blocked: Dictionary[Vector2i, bool] = {}
	func _cell_allowed(cell: Vector2i) -> bool: return in_bounds(cell) and not blocked.has(cell)
	func source_cell_info(_source: Vector2i) -> Dictionary: return {"floor_pair": [1, 1]}

class PhysicsHost extends Node2D:
	var field_map: TestField
	var hud: Node = null
	var world: TwilightWorld
	func constrain_original_motion(actor: CharacterBody2D) -> void: world.constrain_original_motion(actor)

var field := TestField.new()
var world := TwilightWorld.new()
var host := PhysicsHost.new()
var player: TwilightPlayer
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MOVE_STOP_LOG_FAIL ", label)

func hold(cell: Vector2, direction: Vector2, frames: int) -> void:
	player.set_touch_vector(Vector2.ZERO)
	player.global_position = field.coordinates.grid_to_world(cell.x, cell.y)
	player.velocity = Vector2.ZERO
	await physics_frame
	await physics_frame
	LOG.clear()
	player.set_touch_vector(direction)
	for i: int in frames: await physics_frame

func _run() -> void:
	field.coordinates.configure([100, 200], [24, 24])
	field.width = 24
	field.height = 24
	field.loaded = true
	field.definition = {"source_land_id": 4}
	field.policy = {"attribute_rule": FIELD.CLIENT_RULE}
	field.set_meta("current523_source_field", true)
	world.field_map = field
	host.field_map = field
	host.world = world
	root.add_child(host)
	player = preload("res://scenes/Player.tscn").instantiate()
	host.add_child(player)
	player.collision_mask = 4
	BODY_PROFILE.apply(player, true)
	world.player = player
	var forward: Vector2 = field.coordinates.basis_x

	await hold(Vector2(4.5, 10.5), forward, 40)
	check(LOG.rows.is_empty(), "a free walk writes nothing")
	field.blocked[Vector2i(6, 10)] = true
	await hold(Vector2(5.0, 10.5), forward, 60)
	check(LOG.rows.is_empty(), "a detour around one cell writes nothing: %s" % str(LOG.rows))
	for y: int in range(5, 17): field.blocked[Vector2i(6, y)] = true
	await hold(Vector2(5.0, 10.5), forward, 90)
	check(LOG.total == 1 and LOG.rows.size() == 1, "one held stop is one row: %s" % str(LOG.rows))
	if LOG.rows.size() == 1:
		var row: Dictionary = LOG.rows[0]
		check(row.land == 4 and row.x == 105 and row.y == 210 and row.heading == 7, "the row names the original cell and the direction: %s" % str(row))
		check(row.reason == "terrain" and row.cells == 12, "the row names the terrain group in the way: %s" % str(row))
		check(float(row.seconds) >= 1.0, "the row keeps growing while the input is held: %s" % str(row))
	player.set_touch_vector(Vector2.ZERO)
	for i: int in 30: await physics_frame
	check(LOG.total == 1, "standing without input is not a stop")

	# The body stops at something that is not terrain.
	field.blocked.clear()
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(400, 400)
	wall.add_child(shape)
	wall.rotation = forward.angle()
	wall.position = field.coordinates.grid_to_world(8.0, 10.5) + forward.normalized() * 200.0
	host.add_child(wall)
	await hold(Vector2(7.7, 10.5), forward, 1)
	var body_row: Dictionary = LOG.examine(player, field, forward.normalized())
	check(body_row.reason == "actor" and body_row.cells == 0, "a body in the way is not called terrain: %s" % str(body_row))
	player.set_touch_vector(Vector2.ZERO)

	LOG.clear()
	for i: int in LOG.KEEP + 5:
		for step: int in 20: LOG.observe(player, null, forward, Vector2.ZERO, 1.0 / 60.0)
		LOG.released()
	check(LOG.total == LOG.KEEP + 5 and LOG.rows.size() == LOG.KEEP, "only the last %d stops are kept" % LOG.KEEP)
	var report: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "move_stops": LOG.summary()})))
	check(report.get("move_stops", {}).get("total") == LOG.KEEP + 5 and report.move_stops.rows.size() == LOG.KEEP, "the exported report carries them")
	var dirty: Dictionary = LOG.clean({"total": 1, "rows": [{"land": "x", "reason": "이름", "name": "secret", "x": 3}]})
	check(dirty.rows == [{"land": 0, "x": 3, "y": 0, "heading": 0, "cells": 0, "seconds": 0, "reason": "other"}], "only numbers and fixed labels leave the device: %s" % str(dirty))
	check(not REPORT.clean_snapshot({}).has("move_stops"), "a run without stops exports nothing new")

	var started: int = Time.get_ticks_usec()
	for i: int in 100000: LOG.observe(player, null, forward, Vector2(3, 0), 1.0 / 60.0)
	print("MOVE_STOP_LOG_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "walking_usec_per_step": (Time.get_ticks_usec() - started) / 100000.0}))
	host.free()
	world.free()
	quit(0 if failures.is_empty() else 1)
