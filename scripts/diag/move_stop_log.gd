extends RefCounted
## Held move input that gets nowhere (user 2026-12-22: "작은 충돌은 여전한데?").
## The last KEEP stops of at least STOP_SECONDS go to the performance report as
## "move_stops": where, which way, what stood there. Observed from the
## player's own move; while walking it costs one comparison, and one stop is
## examined once. Numbers and fixed labels only.
const KEEP: int = 20
const STOP_SECONDS: float = 0.3
## Travel per physics step below which the body counts as standing (px).
const STILL_PX: float = 0.3
## Cells counted in the blocking group before it is just "large".
const GROUP_LIMIT: int = 64
const N8: Array[Vector2i] = [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]
const REASONS := ["terrain", "corner", "no_ground", "actor", "other"]
static var rows: Array[Dictionary] = []
static var total: int = 0
static var _still: float = 0.0
static var _open: bool = false

static func clear() -> void:
	rows.clear(); total = 0; released()

## No held input (or the body moves again).
static func released() -> void:
	_still = 0.0; _open = false

## One physics step with held input: `heading` is the asked direction.
static func observe(player: CharacterBody2D, field: Object, heading: Vector2, moved: Vector2, delta: float) -> void:
	if moved.length_squared() >= STILL_PX * STILL_PX:
		released()
		return
	_still += delta
	if _open:
		rows[-1]["seconds"] = snappedf(_still, 0.1)
		return
	if _still < STOP_SECONDS: return
	_open = true
	total += 1
	if rows.size() >= KEEP: rows.pop_front()
	var row: Dictionary = examine(player, field, heading)
	row["seconds"] = snappedf(_still, 0.1)
	rows.append(row)

## {land, x, y, heading, reason, cells}: original cell where the body stands,
## the screen direction in eighths (0 right, 2 down), and for terrain the size
## of the 8-connected blocked group (GROUP_LIMIT means that many or more).
static func examine(player: CharacterBody2D, field: Object, heading: Vector2) -> Dictionary:
	var row: Dictionary = {"land": -1, "x": 0, "y": 0, "heading": posmod(int(round(heading.angle() / (PI / 4.0))), 8), "reason": "other", "cells": 0}
	if field == null or not field.has_method("source_cell_info") or not field.has_method("world_to_cell"): return row
	var definition: Dictionary = field.get("definition")
	row.land = int(definition.get("source_land_id", -1))
	var cell: Vector2i = field.world_to_cell(player.global_position)
	var origin: Vector2i = field.coordinates.origin
	row.x = cell.x + origin.x; row.y = cell.y + origin.y
	var ahead: Vector2 = field.coordinates.world_to_grid(player.global_position + heading * 24.0) - field.coordinates.world_to_grid(player.global_position)
	var longest: float = maxf(absf(ahead.x), absf(ahead.y))
	if longest <= 0.0: return row
	var step := Vector2i((ahead / longest).round())
	var blocked: Array[Vector2i] = []
	for offset: Vector2i in [step, Vector2i(step.x, 0), Vector2i(0, step.y)]:
		if offset != Vector2i.ZERO and not blocked.has(cell + offset) and not _open_cell(field, cell + offset): blocked.append(cell + offset)
	if blocked.is_empty():
		if player.test_move(player.global_transform, heading * 4.0): row.reason = "actor"
		return row
	row.reason = "terrain" if blocked[0] == cell + step else "corner"
	var floor_pair: Array = field.source_cell_info(blocked[0] + origin).get("floor_pair", [])
	if floor_pair.is_empty() or floor_pair.has(4294967295): row.reason = "no_ground"
	row.cells = _group(field, blocked[0])
	return row

static func _open_cell(field: Object, cell: Vector2i) -> bool:
	return field.walkable(field.cell_to_world(cell))

static func _group(field: Object, first: Vector2i) -> int:
	var found: Array[Vector2i] = [first]
	var seen: Dictionary = {first: true}
	var head: int = 0
	while head < found.size() and found.size() < GROUP_LIMIT:
		var at: Vector2i = found[head]; head += 1
		for offset: Vector2i in N8:
			var next: Vector2i = at + offset
			if seen.has(next): continue
			seen[next] = true
			if not _open_cell(field, next) and found.size() < GROUP_LIMIT: found.append(next)
	return found.size()

static func summary() -> Dictionary:
	return {"total": total, "rows": rows.duplicate(true)}

## Projection for the exported report (also applied to recovered files).
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var out: Array = []
	if value.get("rows") is Array:
		for entry: Variant in (value.rows as Array).slice(0, KEEP):
			if not entry is Dictionary: continue
			var row: Dictionary = {}
			for key: String in ["land", "x", "y", "heading", "cells", "seconds"]:
				var number: Variant = entry.get(key, 0)
				row[key] = number if (number is int or number is float) and is_finite(float(number)) else 0
			row["reason"] = str(entry.get("reason")) if str(entry.get("reason")) in REASONS else "other"
			out.append(row)
	if out.is_empty(): return {}
	var count: Variant = value.get("total", 0)
	return {"total": int(count) if count is int or count is float else 0, "rows": out}
