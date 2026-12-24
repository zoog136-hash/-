extends RefCounted
## 에스카로스 artifact move. The original help (UIStaticTextData_Korean
## HELPBOX_MISSION_ESCAROS PANEL_4): "쟁취한 아티팩트의 힘을 사용하면, 에스카로스
## 어디에서든 아티팩트로 이동할 수 있을 것이다!"
## Original rows: EscarosArtifact.TeleportTerritoriesID is the arrival box
## around the artifact, EscarosConstant.ArtifactUseCoolTime (5000 ms) the wait
## between uses. The tables name no price: it is free.
## Own reading (docs/escaros_elfforest_territory523_missing_rules.md 7장): an artifact is won
## by a touchdown of this week (content523's weekly record); "에스카로스 어디에서든"
## is the Land that holds the artifacts, not its paid village entrance.
## Kept out of content523.gd: that file keys a baked model.
const HUD = preload("res://scripts/content523/escaros_artifact_hud.gd")
## UITextData_Korean 49064 / UIErrorTextData_Korean 24578.
const NOT_WON := "아티팩트가 활성화되지 않았습니다."
const UNUSABLE := "아티팩트를 사용할 수 없는 상태입니다."
const NOT_HERE := "에스카로스 안에서만 사용할 수 있습니다."
const NO_LANDING := "도착할 수 있는 자리를 찾지 못했습니다."
## Arrival cells tried before giving up; each needs one short walk check.
const LANDING_TRIES := 48
var world: Node
var strip: Control
var _ready_ms: int = 0
var _moving: bool = false

func configure(owner: Node) -> void:
	world = owner

func _model() -> Dictionary:
	return world.content523.models().get("escaros", {})

func _artifacts() -> Array:
	var model: Dictionary = _model()
	return model.get("artifacts", []) if model.get("ok", false) else []

func _here() -> int:
	return int(world.content523.here().get("land_id", 0))

func cooldown_left_ms() -> int:
	return maxi(0, _ready_ms - Time.get_ticks_msec())

## One row per artifact in round order; empty outside its Land.
func rows() -> Array:
	var land: int = _here()
	if land == 0: return []
	var won: Dictionary = {}
	var out: Array = []
	for artifact: Dictionary in _artifacts():
		if int(artifact.land_id) != land: continue
		if won.is_empty():
			won[0] = true
			for record: Dictionary in world.content523.rank_rewards(): won[int(record.artifact)] = int(record.touches) > 0
		out.append({"id":int(artifact.id), "code":str(artifact.code), "name":str(artifact.name), "round":int(artifact.round), "won":bool(won.get(int(artifact.id), false))})
	return out

func _blocked() -> bool:
	var player: Node = world.player
	return _moving or world.death_recovery.blocked() or int(world.hp) <= 0 or player.movement_locked or player.is_stunned() or player.is_held() or player.is_feared() \
		or not world.charge_skill.is_empty() or world.patch523_npc_spells.blocks("CannotTeleport")

func refusal(id: int) -> String:
	for row: Dictionary in rows():
		if int(row.id) != id: continue
		if not row.won: return NOT_WON
		if _blocked(): return UNUSABLE
		var left: int = cooldown_left_ms()
		return "" if left <= 0 else "%d초 후에 사용할 수 있습니다." % ceili(left / 1000.0)
	return NOT_HERE

## A free cell of the original arrival box that walks to the artifact, so the
## player never lands in a pocket behind a wall. The order is drawn: the box
## is the original's "anywhere in here".
func landing(artifact: Dictionary) -> Vector2:
	var field: Object = world.field_map
	if field == null: return Vector2.INF
	var box: Array = artifact.teleport_box
	var middle: Dictionary = field.nearest_clear_point(_point(artifact.cell), 4) if field.has_method("nearest_clear_point") else {}
	if not middle.get("ok", false): return Vector2.INF
	var cells: Array[Vector2i] = []
	for y: int in range(int(box[1]), int(box[3]) + 1):
		for x: int in range(int(box[0]), int(box[2]) + 1): cells.append(Vector2i(x, y))
	var tried: int = 0
	while not cells.is_empty() and tried < LANDING_TRIES:
		var index: int = world.rng.randi_range(0, cells.size() - 1)
		var point: Vector2 = _point([cells[index].x, cells[index].y])
		cells[index] = cells[-1]
		cells.pop_back()
		if not point.is_finite() or not field.walkable(point) or not field.point_clear(point): continue
		tried += 1
		if field.line_clear(point, middle.position) or not world.find_world_path(point, middle.position).is_empty(): return point
	return Vector2.INF

func _point(cell: Array) -> Vector2:
	return world.content523_cell_point(Vector2i(int(cell[0]), int(cell[1])))

func move(id: int) -> Dictionary:
	var reason: String = refusal(id)
	if not reason.is_empty(): return _answer({"ok":false, "reason":reason})
	var artifact: Dictionary = {}
	for row: Dictionary in _artifacts():
		if int(row.id) == id: artifact = row
	var destination: Vector2 = landing(artifact)
	if not destination.is_finite(): return _answer({"ok":false, "reason":NO_LANDING})
	_moving = true
	var land: int = _here()
	var result: Dictionary = await world.travel_map_point(destination, func() -> Dictionary:
		# The ground may have been loaded meanwhile: judge the state again.
		_moving = false
		if _here() != land or _blocked(): return {"ok":false, "reason":UNUSABLE}
		_arrive(destination)
		return {"ok":true})
	_moving = false
	if result.get("ok", false):
		_ready_ms = Time.get_ticks_msec() + int(_model().constants.get("ArtifactUseCoolTime", 5000))
		result["point"] = destination
		result["text"] = "%s(으)로 이동했습니다." % str(artifact.name)
	elif not result.has("reason"): result["reason"] = NO_LANDING
	return _answer(result)

## As the random teleport arrives, and AUTO starts afresh from here: a drop,
## a search or a wander left behind would walk it back across the Land.
func _arrive(destination: Vector2) -> void:
	world.loot_pickup.cancel()
	world._cancel_auto_roam()
	world._clear_auto_target_search()
	world._stable_auto_route.clear()
	world._auto_stall_watch.clear()
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.consumable_service._teleport_player(destination)

func _answer(result: Dictionary) -> Dictionary:
	world.hud.show_message(str(result.get("text", "")) if result.get("ok", false) else str(result.reason))
	_refresh()
	return result

## Once a second (world._process_second); a press judges the live state itself.
func tick() -> void:
	_refresh()

## The strip lives only in the artifacts' Land.
func _refresh() -> void:
	var shown: Array = rows() if world.content523.content_land_ids().has(_here()) else []
	if shown.is_empty():
		if is_instance_valid(strip): strip.queue_free()
		strip = null
		return
	if not is_instance_valid(strip):
		strip = HUD.new()
		strip.configure(world, func(id: int) -> void: move(id))
		var screen: Node = world.hud.get_node("Root")
		screen.add_child(strip)
		# Godot picks Controls by tree order, not z_index: below every window,
		# so a window over the strip takes the press.
		screen.move_child(strip, world.hud.screen_backdrop.get_index())
	strip.present(shown, cooldown_left_ms())
