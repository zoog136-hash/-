extends RefCounted
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
## Test-only positions selected from active source spawn cells. No map edits.
## (The native PNG field helpers were removed with that field, 2026-12-09.)
static func _fits(f: PlayableField, p: Vector2, offsets: Array) -> bool:
	if not p.is_finite() or not f.walkable(p) or not f.point_clear(p) or f.is_safe(p): return false
	for value: Variant in offsets:
		if not value is Vector2: return false
		var q: Vector2 = p + value
		if not q.is_finite() or not f.walkable(q) or not f.point_clear(q) or f.is_safe(q): return false
		if not f.line_clear(p,q): return false
	return true

static func combat(world: Node, offsets: Array = [Vector2(30,0)], motion_distance: float = 0.0) -> Vector2:
	var f: PlayableField = world.get("field_map") as PlayableField
	if f == null: return Vector2.INF
	if f is RemakePlayableField:
		for region: Dictionary in f.data.get("monster_spawn",[]):
			var cells: PackedInt32Array = PackedInt32Array(region.get("source_cells",[]))
			if cells.is_empty(): continue
			var stride: int = maxi(1,ceili(float(cells.size()) / 768.0))
			for i: int in range(0,cells.size(),stride):
				var flat: int = cells[i]
				var p: Vector2 = f.cell_to_world(Vector2i(flat % f.width,flat / f.width))
				if _fits(f,p,offsets): return p
		return Vector2.INF
	var player: Node2D = world.get("player") as Node2D
	var here: Vector2 = player.global_position if player!=null else Vector2.INF
	for p: Vector2 in [here,Vector2(3550,4300)]:
		if _fits(f,p,offsets): return p
	# A new character stands in an original village, a safe zone since
	# 6fd700e2 (2026-12-10): take clear ground on the same field outside it,
	# from the field's own landing search (seeded, so every run is the same).
	if here.is_finite() and f.has_method("random_landing"):
		var random := RandomNumberGenerator.new()
		random.seed = 523
		for attempt: int in 64:
			var p: Vector2 = f.random_landing(random, here, 480.0, 4800.0)
			if _fits(f,p,offsets): return p
	return Vector2.INF

## The field input checks can run against just the starting village and
## Dragon Valley crossroads. The village ring then has no combat cell.
## Never substitute a grid for the map's own safety and collision tests.
static func input_corridor(world: Node, offsets: Array) -> Vector2:
	var field: PlayableField = world.get("field_map") as PlayableField
	if field is Current523AdenSourceField and world.current523_aden_source_active():
		var center: Vector2 = field.coordinates.to_world(Vector2(33267,32414))
		var found: Dictionary = field.nearest_clear_point(center, 10, func(point: Vector2) -> bool:
			return _fits(field, point, offsets))
		if found.get("ok",false): return found.position
	return combat(world, offsets)

## A new character stands in an original village, a safe zone since 64598c78
## (2026-12-10) where casts and attacks are refused before payment (8191b97e).
## A check that fights where the character entered moves it to the field's own
## clear combat ground outside the village first. Outside a village, or
## without a field, the position is kept as it is.
static func leave_village(world: Node, offsets: Array = [Vector2(30,0)]) -> Vector2:
	var player: Node2D = world.get("player") as Node2D
	var f: PlayableField = world.get("field_map") as PlayableField
	if player == null: return Vector2.INF
	if f == null or not f.is_safe(player.global_position): return player.global_position
	var p: Vector2 = combat(world, offsets)
	if p.is_finite(): player.global_position = p
	return player.global_position

## Casting checks must stand on the active field before reading ready()/UI.
## Keep the original map, village and target-root guards intact. Only a launch
## without original definitions/a source pack and without any field may use
## an explicit open grid. Definitions without their map are a failed setup.
static func prepare_casting(world: Node, offsets: Array = []) -> Dictionary:
	var pack_arg: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): pack_arg = true
	var source_required: bool = pack_arg or not SOURCE.not_installed()
	if source_required and not world.current523_aden_source_active():
		await preload("res://tests/qa_class_selection.gd").wait_for_aden_source(world.get_tree(), world)
	var before: Dictionary = casting_state(world)
	if source_required and not world.current523_aden_source_active():
		return {"ok":false, "reason":"original definitions/pack supplied but original casting field is not active", "before":before}
	var field: PlayableField = world.get("field_map") as PlayableField
	var point: Vector2 = world.player.global_position
	if field == null or not _fits(field, point, offsets):
		point = input_corridor(world, offsets) if field != null else Vector2.INF
	var placement: String = "active_field"
	if field == null and not source_required and not world.current523_aden_source_active():
		placement = "open_grid_without_source_pack"
		point = Vector2.ONE * float(world.tile_size) * 0.5
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(-17, -17, 38, 38)
		grid.cell_size = Vector2.ONE * float(world.tile_size)
		grid.update()
		world.astar = grid
	if not point.is_finite():
		return {"ok":false, "reason":"no clear non-village casting ground", "before":before}
	world.player.global_position = point
	world.player.clear_click_path()
	var result: Dictionary = casting_state(world)
	result["before"] = before
	result["placement"] = placement
	result["targets_clear"] = field == null or _fits(field, point, offsets)
	result["ok"] = bool(result.targets_clear) and not bool(result.zone_blocked)
	return result

## Evidence only: never announce a refusal or change game state while reading.
## input_point: the screen point that was tapped (e.g. the quick slot), if any.
static func casting_state(world: Node, input_point: Vector2 = Vector2.INF) -> Dictionary:
	var point: Vector2 = world.player.global_position
	var field: PlayableField = world.get("field_map") as PlayableField
	var state: Dictionary = {"position":[point.x, point.y], "source_active":world.current523_aden_source_active(),
		"zone_blocked":world._skill_zone_blocked(), "targets_hidden":world._source_combat_targets_hidden(),
		"safe":field != null and field.is_safe(point), "walkable":field != null and field.walkable(point),
		"clear":field != null and field.point_clear(point), "message":str(world.hud.message_label.text)}
	# The silent early returns of world._on_quickslot_pressed/_cast_job_skill_input.
	state["hp"] = int(world.hp)
	state["death_blocked"] = world.death_recovery.blocked()
	state["map_loading"] = world.MAP_LOADING.busy(world)
	if input_point.is_finite() and world.hud.has_method("blocks_world_input"):
		state["hud_blocks_input"] = world.hud.blocks_world_input(input_point)
	if field is Current523AdenSourceField:
		var cell: Vector2i = field.coordinates.origin + field.world_to_cell(point)
		state["source_cell"] = [cell.x, cell.y]
	return state
