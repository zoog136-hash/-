extends RefCounted
## AUTO hunt without progress (user 2026-12-21: "스킬은 쓰는데 타격이 안되거나 ...
## 조작할때까지 계속 가만히 서있어").
##
## Whatever the cause, a hunter that neither moved nor landed an attack for
## STALL_MS first walks one legal step to another cell (preferably one the
## target can be hit from), and when that brings no hit either, sets the target
## aside for EXCLUDE_MS and hunts another. A target the player chose is never
## replaced: it is kept and the player is told (NOTICE). A miss counts as
## landed, and a cast that is still running is waited for. TWILIGHT
## rule; the walls, the sight gate, range and hit rolls are unchanged.
## Per tick this compares a few numbers; terrain and bodies are only read when
## a stall is found, at most once per STALL_MS.
const STALL_MS: int = 3000
const EXCLUDE_MS: int = 10000
const STEP_MS: int = 1500
const MOVED_PX: float = 8.0
## A target lost for a moment (exclusion, next search slice) is the same wait.
const GAP_MS: int = 1000
const NOTICE := "선택한 대상을 공격할 수 없습니다 · 길이나 시야가 막혔습니다"

var _since: int = -1
var _anchor: Vector2 = Vector2.INF
## Attacks that arrived (world.player_attacks_landed), and damage of any kind
## the present target took (area casts, summons, poison).
var _landed: int = -1
var _hits: int = 0
var _seen_ms: int = -1
var _actor: int = 0
var _life: int = -1
var _stepped: bool = false
var _step_until: int = 0
## The attack that was running at the last check: it gets one more STALL_MS.
var _running: int = 0
var _noticed_ms: int = -EXCLUDE_MS
## "instance_id:life_id" -> ticks msec until which AUTO leaves this actor alone.
var excluded_until: Dictionary[String, int] = {}

func reset() -> void:
	_since = -1
	_stepped = false
	_step_until = 0

func clear() -> void:
	reset()
	excluded_until.clear()
	_noticed_ms = -EXCLUDE_MS

func excluded(key: String, now: int) -> bool:
	if excluded_until.is_empty() or not excluded_until.has(key): return false
	if excluded_until[key] > now: return true
	excluded_until.erase(key)
	return false

func exclude(key: String, now: int) -> void:
	if excluded_until.size() >= 128: excluded_until.clear()
	excluded_until[key] = now + EXCLUDE_MS

## Tells the player why AUTO stands at a chosen target, once per EXCLUDE_MS.
func notice(world: Node, now: int) -> void:
	if now - _noticed_ms < EXCLUDE_MS: return
	_noticed_ms = now
	if world.hud != null: world.hud.show_message(NOTICE)

## "" hunt on, "step" the player is walking its step aside, "drop" the target
## was set aside. A `chosen` target is kept ("" and the notice).
func tick(world: Node, target: TwilightMonster, now: int, chosen: bool = false) -> String:
	var here: Vector2 = world.player.global_position
	if _since < 0 or now - _seen_ms > GAP_MS:
		reset()
		_since = now
		_anchor = here
		_landed = world.player_attacks_landed
	_seen_ms = now
	if target.get_instance_id() != _actor or target.life_id != _life:
		_actor = target.get_instance_id()
		_life = target.life_id
		_hits = target.damage_hit_count
		_stepped = false
		_step_until = 0
	if world.player_attacks_landed != _landed or target.damage_hit_count != _hits:
		_landed = world.player_attacks_landed
		_hits = target.damage_hit_count
		_since = now
		_stepped = false
		_step_until = 0
	if here.distance_squared_to(_anchor) > MOVED_PX * MOVED_PX:
		_anchor = here
		_since = now
	if _step_until > now:
		if world.player.path_index < world.player.click_path.size(): return "step"
		_step_until = 0
	if now - _since < STALL_MS: return ""
	_since = now
	# Standing for a reason the player is told about (no ammunition, a
	# transform that cannot use the weapon, a movement lock) is not a stall,
	# and neither is a slow attack that is still between two strikes.
	if world.player.movement_locked or world.player.source_523_movement_blocked: return ""
	if world._target_in_current_weapon_range(target):
		if not world._auto_offense_ready(target): return ""
		if world.auto_attack_timer > 0.0 and world.auto_attack_timer * 1000.0 >= STALL_MS * 0.5: return ""
	var action: int = int(world.pending_attack.get("id", 0))
	if action != 0 and action != _running:
		_running = action
		return ""
	if not _stepped:
		_stepped = true
		var route: PackedVector2Array = _side_step(world, target)
		if not route.is_empty():
			world.player.set_click_path(route, route[-1])
			_step_until = now + STEP_MS
			world.FRAME_HITCH.count("auto.stall_step")
			return "step"
	_stepped = false
	if chosen:
		notice(world, now)
		return ""
	exclude(world._auto_target_life_key(target), now)
	world.FRAME_HITCH.count("auto.stall_target")
	return "drop"

func _side_step(world: Node, target: TwilightMonster) -> PackedVector2Array:
	var beside: PackedVector2Array = world._nearby_attack_route(target)
	if not beside.is_empty(): return beside
	var field: Object = world.field_map
	if field == null: return PackedVector2Array()
	var start: Vector2 = world.player.global_position
	var cell: Vector2i = world._world_to_cell(start)
	var best := PackedVector2Array()
	var best_cost: float = INF
	for offset: Vector2i in OriginalPlayableField.DIRECTIONS:
		var finish: Vector2 = world._cell_to_world(cell + offset)
		if start.distance_to(finish) <= MOVED_PX or not world._is_walkable_world(finish) or field.is_safe(finish): continue
		var cost: float = finish.distance_to(target.global_position)
		if not world._has_line_of_sight_world(finish, target.global_position): cost += 100000.0
		if cost < best_cost and world.player._detour_leg_clear(start, finish):
			best = PackedVector2Array([finish])
			best_cost = cost
	return best
