extends RefCounted
## One-shot original pictures of world events whose sprite stands in its own
## small table: teleport (TeleportEffect), standing up again (ConstantData), the
## ground touched to walk there and the grave of a dead character (SpecialSprite).
## Display only; a picture the installed pack lacks is simply not drawn.
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const REVIVE := "ResurrcetionSpriteID" # the original's own spelling

static func _play(world: Node, table: String, row: Dictionary, field: String, point: Vector2) -> bool:
	if row.is_empty() or not is_instance_valid(world) or not is_instance_valid(world.get("player")): return false
	var preview: Variant = world.player.get("original_source_preview")
	return is_instance_valid(preview) and preview.notify_current_source_table_effect(table, row, field, point, 0)

## The TeleportEffect row of the character's level.
static func teleport_row(level: int) -> Dictionary:
	if not SOURCE.source_tables({}).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("TeleportEffect"):
		if level >= int(row.MinLevel) and level <= int(row.MaxLevel): return row
	return {}

static func leave(world: Node, point: Vector2) -> void:
	_play(world, "TeleportEffect", teleport_row(int(world.level)), "LeaveEffectSpriteID", point)

## After the arrival has settled: a new Land may bind the body again, which
## clears the pictures on it.
static func arrive(world: Node) -> void:
	_arrive.call_deferred(weakref(world))

static func _arrive(owner: WeakRef) -> void:
	var world: Variant = owner.get_ref()
	if is_instance_valid(world) and is_instance_valid(world.get("player")): _play(world, "TeleportEffect", teleport_row(int(world.level)), "EnterEffectSpriteID", world.player.global_position)

static func special_row(name: String) -> Dictionary:
	if not SOURCE.source_tables({}, ["SpecialSprite"]).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("SpecialSprite"):
		if row.get("Name") == name: return row
	return {}

static func touch_ground(world: Node, point: Vector2) -> bool:
	return _play(world, "SpecialSprite", special_row("MovementTouchSelector"), "SpriteID", point)

static func revive_row() -> Dictionary:
	if not SOURCE.source_tables({}).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("ConstantData"):
		if row.get("Name") == REVIVE: return row
	return {}

static func revive(world: Node) -> void:
	_play(world, "ConstantData", revive_row(), "Value", world.player.global_position)
