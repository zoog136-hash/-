extends CharacterBody2D
class_name TwilightPlayer
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

signal attack_requested
signal attack_strike(sequence: int)
signal attack_cancelled(sequence: int)

const ANIMATION_CATALOG = preload("res://scripts/animation/animation_catalog.gd")
const MOTION = preload("res://scripts/animation/actor_motion.gd")
const ORIGINAL_SOURCE = preload("res://scripts/animation/original_source_preview.gd")
const SOURCE_WALK = preload("res://scripts/maps/source_walk_speed.gd")
const PATH_PROGRESS = preload("res://scripts/maps/walk_path_progress.gd")
const DETOUR_RETRY_SECONDS: float = 0.25
const DETOUR_POINT_EPSILON: float = 0.08
const DETOUR_FORWARD_STEPS: Array[float] = [1.25, 2.0, 2.5]
var original_source_preview = ORIGINAL_SOURCE.new()
var current523_identity_actor = preload("res://scripts/resources/current523_identity_actor.gd").new()
var original_source_manifest: String = ""
var source_visual_context: Dictionary = {}
var _source_only_class: bool = false
const ANIMATION_PROFILE = preload("res://scripts/animation/animation_profile.gd")
const VISUAL_CONFIG_PATH := "user://twilight_ui_settings.cfg"
var motion: TwilightActorMotion = MOTION.new()
## True while another drawn actor (오림 영웅 외형) stands in for the player's sprites.
var appearance_override_active: bool = false
## 카므플라주 (camouflage_view523.gd); its `body` is drawn instead of the player.
var disguise: Node2D = null
## A normal attack of a MoveAttack buff (move_attack523.gd): walking keeps it.
var attack_walks: bool = false
var class_profile: TwilightAnimationProfile = ANIMATION_PROFILE.new()
var _class_fallback_combat_profile: TwilightAnimationProfile = null
var transform_profile: TwilightAnimationProfile = ANIMATION_PROFILE.new()
var spx_profile: TwilightAnimationProfile = ANIMATION_PROFILE.new()
var spx_sprite: AnimatedSprite2D = null
var spx_effect_sprite: AnimatedSprite2D = null
var spx_actor_id: String = ""
var source_weapon_type: String = "__default__"
var animation_state: String:
	get: return motion.state
var facing8: int:
	get: return motion.facing8
signal auto_toggled(enabled: bool)
signal poison_tick(damage: int)
signal bleed_tick(damage: int)

@export var move_speed: float = 210.0
@export var click_move_speed: float = 225.0
@export var authored_action_fx_enabled: bool = true

@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D
@onready var class_sprite: AnimatedSprite2D = $ClassSprite
@onready var transform_sprite: AnimatedSprite2D = $TransformSprite
@onready var camera: Camera2D = $Camera2D

const CLASS_SHEETS: Array[String] = [
	"",
	"",
	"",
	""
]
const MOVE_STOP = preload("res://scripts/diag/move_stop_log.gd")
const CELL_SIZE: Vector2 = Vector2(148, 116)
const CLICK_ARRIVAL_DISTANCE: float = 5.0
# Visual-only width correction for transformed player sprites; no physics or base class changes.
const TRANSFORM_WIDTH_SCALE: float = 0.90

var touch_vector: Vector2 = Vector2.ZERO
var click_path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var _detour_points := PackedVector2Array()
var _detour_steering := Vector2.ZERO
var _detour_last_position := Vector2.INF
var _detour_retry: float = 0.0
var auto_enabled: bool = false
var manual_navigation: bool = false
var auto_roaming_navigation: bool = false
var movement_locked: bool = false
var source_523_movement_blocked: bool = false
var source_523_spell_blocked: bool = false
var source_523_stunned: bool = false
var source_523_attack_blocked: bool = false
var source_523_poisoned: bool = false

func set_source_523_restrictions(flags: Dictionary) -> void:
	source_523_spell_blocked = bool(flags.get("spell",false)); source_523_stunned = bool(flags.get("stunned",false)); source_523_attack_blocked = bool(flags.get("attack",false))
	source_523_poisoned = bool(flags.get("poisoned",false))
	if motion.active and (source_523_stunned or (source_523_spell_blocked and motion.attack_style == "magic") or source_523_attack_blocked): cancel_attack()
var class_index: int = 0
var facing: int = 0 # 0 down, 1 up, 2 left, 3 right
var attack_clock: float = 0.0
var transform_active: bool = false
var _source_only_transform_key: String = ""
var transform_bob_clock: float = 0.0
## Grows when one of these status timers starts or ends (player_debuffs523.gd).
var status_changes: int = 0
var stun_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (stun_remaining > 0.0): status_changes += 1
		stun_remaining = value
var silence_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (silence_remaining > 0.0): status_changes += 1
		silence_remaining = value
var hold_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (hold_remaining > 0.0): status_changes += 1
		hold_remaining = value
var fear_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (fear_remaining > 0.0): status_changes += 1
		fear_remaining = value
var fear_source_position: Vector2 = Vector2.ZERO
var fear_move_multiplier: float = 0.82
var poison_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (poison_remaining > 0.0): status_changes += 1
		poison_remaining = value
var poison_tick_interval: float = 1.0
var poison_tick_clock: float = 0.0
var poison_tick_damage: int = 0
var bleed_remaining: float = 0.0:
	set(value):
		if (value > 0.0) != (bleed_remaining > 0.0): status_changes += 1
		bleed_remaining = value
var bleed_tick_interval: float = 0.75
var bleed_tick_clock: float = 0.0
var bleed_tick_damage: int = 0
var base_move_speed: float = 210.0
var skill_speed_multiplier: float = 1.0
var equipment_move_speed_multiplier: float = 1.0
var attack_speed_multiplier: float = 1.0
var attack_visual_duration: float = 0.42
var physics_delta: float = 1.0 / 60.0

# Child nodes created at member init are only parented in _ready. If the player
# is freed before entering the tree, free those orphans instead of leaking them.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for orphan: Variant in [original_source_preview, current523_identity_actor]:
		if is_instance_valid(orphan) and orphan is Node and (orphan as Node).get_parent() == null:
			(orphan as Node).free()

func _ready() -> void:
	motion.player_controlled = true
	var installed_manifest: String = preload("res://scripts/lineagem_pack_install.gd").active_manifest()
	if FileAccess.file_exists(installed_manifest):
		original_source_manifest = installed_manifest
	original_source_preview.name = "OriginalSourceInspection"
	# Cached frame plans / composited layer groups (original_source_preview.gd).
	original_source_preview.cached_frames = true
	# The player node moves smoothly; the walk frames' own step is removed
	# (original_source_preview.gd, "Walk root motion").
	original_source_preview.cancel_walk_root_motion = true
	add_child(original_source_preview)
	add_child(preload("res://scripts/resources/current523_world_preview.gd").new())
	add_child(current523_identity_actor)
	base_move_speed = move_speed
	motion.strike.connect(func(id: int) -> void: attack_strike.emit(id))
	motion.cancelled.connect(func(id: int) -> void: attack_cancelled.emit(id))
	set_class_index(class_index)
	navigation_agent.path_desired_distance = 8.0
	navigation_agent.target_desired_distance = 16.0
	navigation_agent.avoidance_enabled = false
	camera.enabled = true
	var shadow: Node2D = preload("res://scripts/animation/actor_shadow.gd").new()
	shadow.name = "GroundShadow"
	add_child(shadow)
	if authored_action_fx_enabled:
		var action_fx: TwilightPlayerActionFX = preload("res://scripts/animation/player_action_fx.gd").new()
		action_fx.name = "PlayerActionFX"
		action_fx.actor = self
		action_fx.z_index = 6
		add_child(action_fx)
	spx_sprite = AnimatedSprite2D.new()
	spx_sprite.name = "ExternalSPXActor"
	spx_sprite.z_index = class_sprite.z_index
	# AnimatedSprite2D uses the actor's foot anchor; physics and click targets stay unchanged.
	add_child(spx_sprite)
	spx_sprite.hide()
	spx_effect_sprite = AnimatedSprite2D.new()
	spx_effect_sprite.name = "ExternalSPXEffects"
	spx_effect_sprite.z_index = spx_sprite.z_index + 1
	var source_material := ShaderMaterial.new()
	source_material.shader = preload("res://assets/effects/source_spx_additive.gdshader")
	spx_effect_sprite.material = source_material
	add_child(spx_effect_sprite)
	spx_effect_sprite.hide()

func _physics_process(delta: float) -> void:
	if FRAME_HITCH._trail_until_msec != 0: FRAME_HITCH.trail("player.begin")
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_physics_step(delta)
	FRAME_HITCH.add_self("player", hitch_started, hitch_nested)

func _physics_step(delta: float) -> void:
	physics_delta = delta
	transform_bob_clock += delta
	# Inclusive sub-timings for the phone hitch record (one 172 ms "캐릭터").
	var status_started: int = FRAME_HITCH.now()
	_tick_stun(delta)
	_tick_silence(delta)
	_tick_hold(delta)
	_tick_fear(delta)
	_tick_poison(delta)
	_tick_bleed(delta)
	FRAME_HITCH.detail("player.status", status_started)
	var host: Node=get_parent()
	if host!=null and host.get("halphas_star")!=null and (host.halphas_star.combat.frozen(self) or not host.halphas_star.combat.charge.is_empty()):
		cancel_attack();velocity=Vector2.ZERO;touch_vector=Vector2.ZERO;clear_click_path();_update_visual(delta);return
	if is_stunned():
		cancel_attack()
		velocity = Vector2.ZERO
		touch_vector = Vector2.ZERO
		clear_click_path()
		_move_on_map()
		_update_visual(delta)
		return
	var ui_blocks: bool = get_parent().get("hud") != null and get_parent().hud.has_method("blocks_keyboard_input") and get_parent().hud.blocks_keyboard_input()
	if not ui_blocks and Input.is_action_just_pressed("attack") and not is_feared():
		attack_requested.emit()
	if not ui_blocks and Input.is_action_just_pressed("toggle_auto"):
		set_auto_enabled(not auto_enabled)

	if is_held() or source_523_movement_blocked:
		velocity = Vector2.ZERO
		touch_vector = Vector2.ZERO
		clear_click_path()
		_move_on_map()
		_update_visual(delta)
		return

	if is_feared():
		cancel_attack()
		touch_vector = Vector2.ZERO
		clear_click_path()
		velocity = _fear_velocity()
		_move_on_map()
		_update_facing(velocity)
		_update_visual(delta)
		return

	if movement_locked:
		velocity = Vector2.ZERO
		_move_on_map()
		_update_visual(delta)
		return

	var keyboard: Vector2 = Vector2.ZERO if ui_blocks else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var manual: Vector2 = keyboard
	if manual.length_squared() < 0.01:
		manual = Vector2.ZERO if ui_blocks and _stick_blocked() else touch_vector
	if manual.length_squared() > 0.01 and _firing_charged_shot(): manual = Vector2.ZERO

	var steering := Vector2.ZERO
	if manual.length_squared() > 0.01:
		if not (attack_walks and motion.active): cancel_attack()
		if not click_path.is_empty() or manual_navigation: clear_click_path()
		steering = SOURCE_WALK.cell_direction(_route_coordinates(), manual).normalized()
		velocity = _walk_velocity(steering, move_speed)
	else:
		velocity = _click_path_velocity()

	_move_on_map(true, steering)
	_update_facing(velocity)
	_update_visual(delta)

func _click_path_velocity() -> Vector2:
	if path_index >= click_path.size():
		return Vector2.ZERO
	# Never turn back to a route point already walked past (walk_path_progress.gd).
	path_index = PATH_PROGRESS.first_ahead(global_position, click_path, path_index, _route_coordinates(), _route_line_clear)
	var next_point: Vector2 = click_path[path_index]
	var distance: float = global_position.distance_to(next_point)
	# Within 5 px of a route point the walk turns to the next one, unless the
	# field blocks that straight walk from here (a diagonal corner step the
	# route takes from the exact cell centre): then finish on the point first.
	while distance <= CLICK_ARRIVAL_DISTANCE and (distance < 0.05 or path_index + 1 >= click_path.size() or _route_line_clear(global_position, click_path[path_index + 1]) or not _route_has_field()):
		path_index += 1
		if path_index >= click_path.size():
			return Vector2.ZERO
		next_point = click_path[path_index]
		distance = global_position.distance_to(next_point)
	var direction: Vector2 = global_position.direction_to(next_point)
	var room: float = distance
	# On an original Land the leg is walked in the original's eight cell
	# directions (diagonal steps, then straight), never an off-grid line.
	var leg: Dictionary = _route_cell_leg_to(next_point)
	if not leg.is_empty():
		direction = leg.direction
		room = maxf(float(leg.length), 0.0)
	var speed: float = _walk_velocity(direction, click_move_speed).length()
	return direction * minf(speed, room / maxf(physics_delta, 0.001))

func _route_cell_leg_to(point: Vector2) -> Dictionary:
	return SOURCE_WALK.cell_leg(_route_coordinates(), global_position, point, _route_line_clear if _route_has_field() else Callable())

## Walk animation clock on an original 523 Land: one walk loop of the
## original actor is one cell step, so its own clock is scaled to finish the
## loop in exactly the step time at the current speed (source_walk_speed.gd).
var _walk_clock_scale: float = 1.0

static func walk_clock_scale(cycle_seconds: float, multiplier: float) -> float:
	if cycle_seconds <= 0.0: return 1.0
	return cycle_seconds / SOURCE_WALK.step_seconds(multiplier)

func _source_walk_clock() -> float:
	_walk_clock_scale = 1.0
	if motion.active or not motion.state in ["walk", "run"] or not original_source_preview.source_role() in ["walk", "run"]: return 1.0
	var coordinates: Variant = SOURCE_WALK.coordinates_of(get_parent().get("field_map") if get_parent() != null else null)
	if coordinates == null: return 1.0
	_sync_root_motion_cell_steps(coordinates)
	# A slowed or partly blocked move keeps the same stride per cell.
	var speed_ratio: float = 1.0
	var full: float = _walk_velocity(velocity, 0.0).length()
	if full > 0.001: speed_ratio = clampf(get_real_velocity().length() / full, 0.0, 1.0)
	_walk_clock_scale = walk_clock_scale(original_source_preview.role_cycle_seconds(original_source_preview.source_role()), walk_speed_multiplier()) * speed_ratio
	return _walk_clock_scale

## Movement action shown on an original 523 Land (user report 2026-11-19,
## "이젠 왜 뛰지 않고 걷는거지"; user decision: as the original, walk normally
## and run from acceleration stage 1). The original declares a separate run
## actor per character (SpriteRun: elf 15282 -> 15284, 15270 -> 15272) with the
## walk's timing (8 frames x 2 ticks = PlayerDelay 16 at PlayerFrameRate 36,
## one cell per loop) and turns it on with RunSpritePoint, which only the
## 1단/2단/3단 acceleration buffs grant (source_run_points.gd). The points come
## from the buffs the world applies (any record naming its original BuffClass);
## when none of them carries RunSpritePoint, TWILIGHT 근사: a total speed
## multiplier above the base walk counts as stage 1. The old px/s threshold
## (actor_motion.gd, reference 210 px/s) is not used here: since the original
## walk speed (#642) it could never be reached.
const RUN_POINTS = preload("res://scripts/animation/source_run_points.gd")
const SOURCE_RUN_MIN_MULTIPLIER: float = 1.0 + 0.001
## Last evaluation, for tools and tests: {"known", "points", "run", "origin"}.
var source_run_status: Dictionary = {}

func source_run_accelerated() -> bool:
	source_run_status = source_run_decision(RUN_POINTS.from_world(get_parent()), walk_speed_multiplier())
	return bool(source_run_status.run)

## Run or walk from the applied RunSpritePoint (`found`, source_run_points.gd)
## or, when no applied effect carries one, from the speed multiplier.
static func source_run_decision(found: Dictionary, multiplier: float) -> Dictionary:
	var known: bool = bool(found.get("known", false))
	var points: int = int(found.get("points", 0))
	if known: return {"known": true, "points": points, "run": points >= 1, "origin": "RunSpritePoint"}
	return {"known": false, "points": 0, "run": multiplier > SOURCE_RUN_MIN_MULTIPLIER, "origin": "TWILIGHT_approx_move_speed_multiplier"}

func source_move_state(state: String) -> String:
	if not state in ["walk", "run"]: return state
	if SOURCE_WALK.coordinates_of(get_parent().get("field_map") if get_parent() != null else null) == null: return state
	return "run" if source_run_accelerated() else "walk"

## The walk root-motion cancel uses the field's exact one-cell steps, in the
## preview's own (source pixel) space.
var _root_motion_steps_key: String = ""
func _sync_root_motion_cell_steps(coordinates: Object) -> void:
	var preview_scale: Vector2 = original_source_preview.scale
	var key: String = "%s|%s|%s" % [str(coordinates.get("basis_x")), str(coordinates.get("basis_y")), str(preview_scale)]
	if key == _root_motion_steps_key: return
	_root_motion_steps_key = key
	var steps: Array[Vector2] = []
	if absf(preview_scale.x) > 0.0001 and absf(preview_scale.y) > 0.0001:
		for step: Vector2 in SOURCE_WALK.cell_steps(coordinates): steps.append(step / preview_scale)
	original_source_preview.root_motion_cell_steps = steps

## Total speed multiplier (equipment/buffs and skills) over the base walk.
func walk_speed_multiplier() -> float:
	return equipment_move_speed_multiplier * skill_speed_multiplier

## On an original 523 Land the original walk (source_walk_speed.gd:
## ListSprAction Walk, one cell per 16/36 s, Chebyshev cells); elsewhere the
## existing flat `legacy_speed` px/s.
func _walk_velocity(direction: Vector2, legacy_speed: float) -> Vector2:
	if direction.length_squared() < 0.000001: return Vector2.ZERO
	var coordinates: Variant = SOURCE_WALK.coordinates_of(get_parent().get("field_map") if get_parent() != null else null)
	if coordinates == null: return direction.normalized() * legacy_speed * walk_speed_multiplier()
	return SOURCE_WALK.velocity(coordinates, direction, SOURCE_WALK.cells_per_second() * walk_speed_multiplier())

func _update_facing(motion_vector: Vector2) -> void:
	if motion.active: return
	# A walk/run turns in motion.advance (face_moving: one-step corner headings
	# are not drawn); from a stand the first step faces at once.
	if motion.state in ["walk", "run"]: return
	motion.face(motion_vector)
	facing = motion.facing4

var _source_visual_delta: float = 0.0
var _source_visual_frame: int = -1

func _update_visual(delta: float) -> void:
	var started: int = FRAME_HITCH.now()
	_update_visual_timed(delta)
	FRAME_HITCH.detail("player.visual", started)

func _update_visual_timed(delta: float) -> void:
	var show_spx: bool = not _source_only_class and not transform_active and spx_sprite != null and not spx_actor_id.is_empty()
	motion.profile = transform_profile if transform_active else (spx_profile if show_spx else class_profile)
	var show_original: bool = (transform_active or _source_only_class) and original_source_preview.installed()
	var source_only_pending: bool = (_source_only_class or (not _source_only_transform_key.is_empty() and original_source_preview.current523_source_required(_source_only_transform_key))) and not show_original
	_refresh_visual_visibility()
	motion.advance(delta, get_position_delta() / maxf(delta, 0.001))
	facing = motion.facing4
	attack_clock = maxf(0.0, motion.attack_duration - motion.attack_elapsed) if motion.active else 0.0
	var active_sprite: AnimatedSprite2D = transform_sprite if transform_active else (spx_sprite if show_spx else class_sprite)
	if show_original:
		# The original actor is drawn once per rendered frame, but this runs on
		# every physics step (several per frame when the frame is slow; the
		# phone measured ~28 ms per call, 16 calls/s at 10 fps). Advance it once
		# per process frame with the accumulated time; the next frame catches
		# up any later step (state/attack sequence are read again then).
		_source_visual_delta += delta
		var frame: int = Engine.get_process_frames()
		# Direct calls outside the engine's physics step (tools, tests) advance
		# every time, as before.
		if frame != _source_visual_frame or not Engine.is_in_physics_frame():
			_source_visual_frame = frame
			var source_started: int = FRAME_HITCH.now()
			if not is_disguised(): _advance_player_source(_source_visual_delta * _source_walk_clock(), source_move_state(motion.state))
			FRAME_HITCH.detail("player.source", source_started)
			_source_visual_delta = 0.0
			var warm_started: int = FRAME_HITCH.now()
			original_source_preview.keep_cooked_warm()
			FRAME_HITCH.detail("player.cooked_warm", warm_started)
	elif not source_only_pending:
		original_source_preview.release_cooked_warm()
		motion.apply(active_sprite, active_sprite.get_meta("base_scale", Vector2.ONE))
	if spx_effect_sprite != null and spx_effect_sprite.visible:
		if spx_effect_sprite.sprite_frames.has_animation(spx_sprite.animation):
			spx_effect_sprite.animation = spx_sprite.animation
			spx_effect_sprite.set_frame_and_progress(spx_sprite.frame, spx_sprite.frame_progress)
			spx_effect_sprite.transform = spx_sprite.transform
			spx_effect_sprite.flip_h = spx_sprite.flip_h
			spx_effect_sprite.modulate = spx_sprite.modulate

func _refresh_visual_visibility() -> void:
	# Derive current presentation instead of restoring a snapshot of an old form.
	var show_spx: bool = not _source_only_class and not transform_active and is_instance_valid(spx_sprite) and not spx_actor_id.is_empty()
	var show_original: bool = (transform_active or _source_only_class) and is_instance_valid(original_source_preview) and original_source_preview.installed()
	var source_only_pending: bool = (_source_only_class or (not _source_only_transform_key.is_empty() and original_source_preview.current523_source_required(_source_only_transform_key))) and not show_original
	var sample: Node = get_node_or_null("Current523EstimatedWorldPreview")
	var estimated: bool = sample != null and sample.is_player_override_active()
	estimated = estimated or (is_instance_valid(current523_identity_actor) and current523_identity_actor.is_player_override_active())
	# TWILIGHT 근사: an Orim hero appearance (orim523_hero_visual) is drawn instead of the player's own look.
	estimated = estimated or appearance_override_active or is_disguised()
	if is_instance_valid(class_sprite): class_sprite.visible = not source_only_pending and not show_original and not transform_active and not show_spx and not estimated
	if is_instance_valid(transform_sprite): transform_sprite.visible = not source_only_pending and transform_active and not show_original and not estimated
	if is_instance_valid(spx_sprite): spx_sprite.visible = not source_only_pending and show_spx and not estimated
	if is_instance_valid(spx_effect_sprite): spx_effect_sprite.visible = not source_only_pending and show_spx and spx_effect_sprite.sprite_frames != null and not estimated
	if is_instance_valid(original_source_preview): original_source_preview.visible = show_original and not estimated
	var shadow: CanvasItem = get_node_or_null("GroundShadow") as CanvasItem
	if shadow != null: shadow.visible = not source_only_pending and not show_original and not motion.profile.embedded_shadow and not estimated
	var effects: CanvasItem = get_node_or_null("PlayerActionFX") as CanvasItem
	if effects != null: effects.visible = not source_only_pending and not show_original and not estimated and (motion.active or motion.move_ratio > .10)

func is_disguised() -> bool:
	return is_instance_valid(disguise) and is_instance_valid(disguise.body)

func face_target(position_value: Vector2) -> void:
	motion.face(position_value - global_position)
	facing = motion.facing4

func _advance_player_source(delta: float, state: String) -> void:
	if motion.attack_style == "bow" and (motion.active or state in ["attack","recovery"]):
		var weapon := int(source_visual_context.get("source_weapon_type", 0))
		var expected := int(preload("res://scripts/resources/current523_source_bank.gd").SHOT_ACTIONS.get(weapon, -1))
		var binding: Dictionary = original_source_preview.source_weapon_status
		if expected < 0 or binding.get("requested_weapon_type") != weapon or binding.get("source_actions",{}).get("attack") != expected:
			# Unavailable shot: keep the original body, facing and gameplay marker.
			original_source_preview.cancel_source_attack()
			original_source_preview.advance_source(delta, "idle" if state in ["attack","recovery"] else state, motion.facing8, motion.sequence, false)
			return
	original_source_preview.advance_source(delta, state, motion.facing8, motion.sequence, motion.active)

func start_combat_attack(aim: Vector2, duration: float, style: String, marker: float = -1.0) -> int:
	if motion.dead or is_stunned() or is_feared(): return -1
	attack_walks = false
	attack_visual_duration = duration
	attack_clock = duration
	return motion.begin_attack(duration, aim - global_position, style, marker)

func cancel_attack() -> void:
	original_source_preview.cancel_source_attack()
	motion.cancel_attack()
	attack_clock = 0.0

func combat_hit_position() -> Vector2:
	return global_position + motion.profile.hit_position

func combat_projectile_origin() -> Vector2:
	# A legacy class sheet changes presentation layout only. Keep the native
	# class's original aim-space release origin while that fallback is visible.
	if motion.profile == class_profile and _class_fallback_combat_profile != null:
		_class_fallback_combat_profile.projectile_origin = class_profile.projectile_origin
		return global_position + _class_fallback_combat_profile.projectile_offset(motion.direction)
	return global_position + motion.profile.projectile_offset(motion.direction)

func set_class_index(value: int) -> void:
	class_index = clampi(value, 0, CLASS_SHEETS.size() - 1)
	class_profile = ANIMATION_CATALOG.for_record("class", {"sourceId":str(class_index)}, CLASS_SHEETS[class_index])
	if class_profile.frames_path.is_empty():
		class_profile.layout = "class5"
		class_profile.reference_speed = 210.0
		class_profile.dedicated_attack = true
		class_profile.sprite_offset = Vector2(0, -46)
	motion.profile = transform_profile if transform_active else class_profile
	if not transform_active and _source_only_transform_key.is_empty():
		_configure_current_source_class()
		if _source_only_class: return
	_build_class_frames(CLASS_SHEETS[class_index])
	if not transform_active:
		class_sprite.visible = true

## `pose`: the shown pose, when the caller has already cleared the body.
func _configure_current_source_class(pose: Dictionary = {}) -> void:
	# Class selection is presentation-only. The current character context comes
	# from the world owner, not the unrelated four-sheet class_index selector.
	var was_source_class: bool = _source_only_class
	var options: Dictionary = preload("res://scripts/resources/current523_source_bank.gd").options(source_visual_context)
	_source_only_class = bool(options.get("enabled",false))
	if not _source_only_class:
		if was_source_class:
			original_source_preview.clear()
			_build_class_frames(CLASS_SHEETS[class_index])
		return
	class_sprite.stop()
	class_sprite.sprite_frames = null
	if not original_source_preview.current523_card_matches("class:current523",source_visual_context):
		if pose.is_empty(): pose = original_source_preview.source_pose()
		if original_source_preview.configure("class:current523",original_source_manifest,source_visual_context):
			# Drawn in this call, as a transform's body is: configure() empties the
			# body and only a physics step drew it again, so every weapon change
			# showed one frame without a body, and a held player (death screen,
			# open Orim card) kept none until it could move again.
			original_source_preview.resume_source_pose(pose)
			_advance_player_source(0.0, source_move_state(motion.state))
	_refresh_visual_visibility()

func _build_class_frames(path: String) -> void:
	var source: SpriteFrames = ANIMATION_CATALOG.frames_for_profile(class_profile, path)
	_class_fallback_combat_profile = null
	# These four original sheets have five columns and five rows. An optional
	# native pack's directional8 layout must never be applied to their pixels.
	if path in CLASS_SHEETS and class_profile.frames_path.get_extension() in ["tres", "res"] and not _usable_authored_class_frames(source, class_profile.frames_path):
		_class_fallback_combat_profile = class_profile
		class_profile = class_profile.duplicate(true) as TwilightAnimationProfile
		class_profile.frames_path = ""
		class_profile.animation_names.clear()
		class_profile.layout = "class5"
		class_profile.dedicated_attack = true
		class_profile.sprite_offset = Vector2(0, -46)
		source = ANIMATION_CATALOG.frames(path, "class5")
		if not transform_active:
			motion.profile = class_profile
	class_sprite.sprite_frames = source
	class_sprite.set_meta("base_scale", Vector2.ONE * (class_profile.pixel_scale if class_profile.pixel_scale > 0.0 else 1.0))
	class_sprite.pause()

func _usable_authored_class_frames(source: SpriteFrames, expected_path: String) -> bool:
	if source == null or source.resource_path != expected_path:
		return false
	var found: bool = false
	for animation: String in source.get_animation_names():
		for phase: int in range(source.get_frame_count(animation)):
			var texture: Texture2D = source.get_frame_texture(animation, phase)
			while texture is AtlasTexture:
				texture = (texture as AtlasTexture).atlas
			if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
				return false
			found = true
	return found

func set_transform_visual(path: String, _speed_multiplier: float, profile_value: TwilightAnimationProfile = null) -> void:
	_source_only_class = false
	var previous_native_sprite: int = int(original_source_preview._record.get("source_sprite_id", -1))
	var previous_native_key: String = transform_profile.profile_id if transform_profile != null else ""
	transform_profile = profile_value if profile_value != null else ANIMATION_CATALOG.for_record("transform", {}, path)
	transform_profile.resource_path_hint = path
	var source_required: bool = original_source_preview.current523_source_required(transform_profile.profile_id)
	_source_only_transform_key = transform_profile.profile_id if source_required else ""
	if source_required:
		current523_identity_actor.clear()
		transform_sprite.stop()
		transform_sprite.sprite_frames = null
	else: current523_identity_actor.configure(transform_profile.profile_id, source_visual_context)
	# Reapplying the same native identity must not reset its pose/event timeline.
	var selected: Dictionary = preload("res://scripts/lineagem_base508.gd").select_visual_key(transform_profile.profile_id, source_visual_context) if not source_required and transform_profile.profile_id.begins_with("transform:m508:") else {}
	var unchanged_native: bool = (not source_required and previous_native_key == transform_profile.profile_id and selected.get("status", "") == "selected" and int(selected.get("sprite_id", -2)) == previous_native_sprite and original_source_preview._manifest_path == original_source_manifest and int(original_source_preview.source_weapon_status.get("requested_weapon_type",0)) == int(source_visual_context.get("source_weapon_type",0))) or original_source_preview.current523_card_matches(transform_profile.profile_id,source_visual_context)
	# Native sc/mu composition and origin remain unverified.
	if unchanged_native or original_source_preview.configure(transform_profile.profile_id, original_source_manifest, source_visual_context):
		transform_active = true
		motion.profile = transform_profile
		class_sprite.hide()
		transform_sprite.hide()
		if not unchanged_native: _advance_player_source(0.0, motion.state)
		if (transform_profile.profile_id.begins_with("transform:m508:") or transform_profile.profile_id.begins_with("transform:m523:")) and (previous_native_key != transform_profile.profile_id or previous_native_sprite != int(original_source_preview._record.get("source_sprite_id", -1))):
			original_source_preview.notify_source_global_event("polymorph", motion.facing8)
		return
	# A verified identity with missing pixels/variant context never borrows legacy artwork.
	if source_required:
		transform_active = false
		transform_sprite.hide()
		_refresh_visual_visibility()
		return
	var frames: SpriteFrames = ANIMATION_CATALOG.frames_for_profile(transform_profile, path)
	var names: PackedStringArray = frames.get_animation_names()
	var texture: Texture2D = ANIMATION_CATALOG.first_texture(frames)
	if texture == null:
		clear_transform_visual()
		return
	transform_sprite.stop()
	transform_sprite.sprite_frames = frames
	transform_sprite.animation = names[0]
	var scale_value: float = transform_profile.pixel_scale if transform_profile.pixel_scale > 0.0 else 120.0 / maxf(1.0, texture.get_height())
	transform_sprite.set_meta("base_scale", Vector2(scale_value * TRANSFORM_WIDTH_SCALE, scale_value))
	transform_active = true
	motion.profile = transform_profile
	class_sprite.stop()
	class_sprite.visible = false
	transform_sprite.visible = true
	# Keep position, current attack sequence, AUTO and all combat stats intact.
	motion.apply(transform_sprite, transform_sprite.get_meta("base_scale", Vector2.ONE))

# Only "default" (no external body) is accepted.
func select_external_spx_actor(id: String) -> bool:
	if id.is_empty() or id == "default":
		spx_actor_id = ""
		if spx_sprite != null: spx_sprite.hide()
		if spx_effect_sprite != null: spx_effect_sprite.hide()
		return true
	# The external L1J SPX actor packs were retired 2026-12-09 (original 523
	# class bodies only): a stored actor id selects nothing.
	return false

func set_source_weapon_visual(weapon: String) -> void:
	source_weapon_type = weapon
	var native_weapon:int=preload("res://scripts/animation/source_weapon_banks.gd").local_type(weapon)
	source_visual_context["source_weapon_type"]=native_weapon
	source_visual_context["local_weapon_type"]=weapon
	current523_identity_actor.update_context(source_visual_context)
	var native_transform: bool = transform_profile != null and (transform_profile.profile_id.begins_with("transform:m508:") or transform_profile.profile_id.begins_with("transform:m523:"))
	var source_required: bool = native_transform and not _source_only_transform_key.is_empty() and _source_only_transform_key == transform_profile.profile_id and original_source_preview.current523_source_required(transform_profile.profile_id)
	# The existing equipment/speed event also admits a newly connected private
	# bank or changed source context while the weapon family stays the same.
	# Keep the current pose when the selected key, context and bank still match.
	var rebind_source: bool = source_required and not original_source_preview.current523_card_matches(transform_profile.profile_id,source_visual_context)
	var rebind_installed: bool = native_transform and transform_active and original_source_preview.installed() and int(original_source_preview.source_weapon_status.get("requested_weapon_type",0)) != native_weapon
	if rebind_source or rebind_installed:
		if original_source_preview.configure(transform_profile.profile_id,original_source_manifest,source_visual_context):
			if source_required:
				transform_active = true
				motion.profile = transform_profile
			_advance_player_source(0.0, motion.state)
		elif source_required:
			transform_active = false
		if source_required: _refresh_visual_visibility()
	if not transform_active and _source_only_transform_key.is_empty(): _configure_current_source_class()
	if spx_sprite == null or spx_actor_id.is_empty(): return
	var group: String = ""
	if weapon.is_empty(): group = "unarmed"
	elif weapon in ["한손검", "검", "단검"]: group = "onehand"
	elif weapon in ["양손검", "그레이트소드"]: group = "largesword"
	elif weapon in ["도끼", "둔기"]: group = "axe"
	elif weapon == "체인소드": group = "chain"
	spx_profile.animation_names.clear()
	if not group.is_empty():
		for role: String in ["idle", "walk", "attack", "hit"]:
			for direction: int in range(8):
				var key: String = role + "_" + group + "_" + str(direction)
				if spx_sprite.sprite_frames.has_animation(key):
					spx_profile.animation_names[role + ":" + str(direction)] = key
	motion.invalidate_pose()

func _class_direction_animation_name(direction_value: int) -> String:
	match direction_value:
		1: return "walk_up"
		2: return "walk_left"
		3: return "walk_right"
		_: return "walk_down"

func _direction_animation_name(direction_value: int) -> String:
	match direction_value:
		1: return "dir_up"
		2: return "dir_left"
		3: return "dir_right"
		_: return "dir_down"

func clear_transform_visual() -> void:
	_source_only_transform_key = ""
	current523_identity_actor.clear()
	var pose: Dictionary = original_source_preview.source_pose()
	original_source_preview.clear()
	transform_active = false
	motion.profile = class_profile
	transform_sprite.rotation = 0.0
	transform_sprite.stop()
	transform_sprite.visible = false
	class_sprite.visible = true
	_configure_current_source_class(pose)
	_refresh_visual_visibility()

func set_equipment_speed_multipliers(move_multiplier: float, attack_multiplier: float) -> void:
	equipment_move_speed_multiplier = clampf(move_multiplier, 0.5, 2.5)
	attack_speed_multiplier = clampf(attack_multiplier, 0.5, 4.0)

func set_skill_speed_multiplier(value: float) -> void:
	skill_speed_multiplier = clampf(value, 0.5, 2.0)

func set_touch_vector(value: Vector2) -> void:
	touch_vector = value.limit_length(1.0)

func set_click_path(points: PackedVector2Array, target: Vector2) -> void:
	_reset_obstacle_detour()
	manual_navigation = false
	auto_roaming_navigation = false
	if not points.is_empty() and not (attack_walks and motion.active): cancel_attack()
	click_path = points
	# A route searched from here starts at this cell's centre; the player may
	# already be past it (auto pursuit searches again every 0.65 s).
	path_index = PATH_PROGRESS.first_ahead(global_position, points, 0, _route_coordinates(), _route_line_clear)
	navigation_agent.target_position = target

## Cell coordinates of the original 523 Land the player walks on, else null.
func _route_coordinates() -> Object:
	var coordinates: Variant = SOURCE_WALK.coordinates_of(get_parent().get("field_map") if get_parent() != null else null)
	return coordinates as Object if coordinates is Object else null

## The field's straight-walk test for skipping a passed route point; no field
## (legacy A* maps) never skips.
func _route_line_clear(from: Vector2, to: Vector2) -> bool:
	var field: Variant = get_parent().get("field_map") if get_parent() != null else null
	return field is Object and is_instance_valid(field) and (field as Object).has_method("line_clear") and bool((field as Object).call("line_clear", from, to))

func _route_has_field() -> bool:
	var field: Variant = get_parent().get("field_map") if get_parent() != null else null
	return field is Object and is_instance_valid(field) and (field as Object).has_method("line_clear")

## Speed (px/s) the current route walk wants this frame, 0 without a route.
func intended_walk_speed() -> float:
	if path_index >= click_path.size(): return 0.0
	if has_active_obstacle_detour():
		return _walk_velocity(global_position.direction_to(_detour_points[0]), click_move_speed).length()
	var leg: Dictionary = SOURCE_WALK.cell_leg(_route_coordinates(), global_position, click_path[path_index])
	return _walk_velocity(leg.direction if not leg.is_empty() else global_position.direction_to(click_path[path_index]), click_move_speed).length()

func clear_click_path() -> void:
	_reset_obstacle_detour()
	manual_navigation = false
	auto_roaming_navigation = false
	click_path = PackedVector2Array()
	path_index = 0

func show_miss() -> void:
	_show_combat_text("MISS", Color(0.78, 0.86, 1.0, 1.0), Vector2(-38.0, -112.0))

func show_received_damage(amount: int, critical: bool = false, _kind: String = "melee", source: Vector2 = Vector2.ZERO) -> void:
	var world: Node = get_parent()
	if not world is TwilightWorld or world.original_skills==null or world.original_skills.stat("ignoreDamageMotion")<=0:
		motion.react(critical, source.direction_to(combat_hit_position()))
	var display_text: String = ("CRIT " + str(amount)) if critical else str(amount)
	var display_color: Color = Color(1.0, 0.20, 0.12, 1.0) if critical else Color(1.0, 0.38, 0.32, 1.0)
	_show_combat_text(display_text, display_color, Vector2(-38.0 if critical else -28.0, -112.0))

func _show_combat_text(text_value: String, color_value: Color, start_position: Vector2) -> void:
	# Live combat reports through the HUD log and status bar. Preview scenes
	# still use the standalone captions to inspect hits and status effects.
	if get_parent() is TwilightWorld: return
	if get_parent().has_method("show_combat_number"):
		get_parent().show_combat_number(global_position + Vector2(0, start_position.y), text_value, color_value, text_value.begins_with("CRIT"))
		return
	var label: Label = Label.new()
	label.text = text_value
	label.position = start_position
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color_value)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05, 1.0))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 40
	add_child(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector2(0.0, -34.0), 0.55)
	tween.tween_property(label, "modulate:a", 0.0, 0.55)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)

func _tick_poison(delta: float) -> void:
	if poison_remaining <= 0.0 or poison_tick_damage <= 0:
		return
	var active_delta: float = minf(delta, poison_remaining)
	poison_remaining = maxf(0.0, poison_remaining - delta)
	poison_tick_clock -= active_delta
	while poison_tick_clock <= 0.0 and poison_tick_damage > 0:
		poison_tick.emit(poison_tick_damage)
		poison_tick_clock += poison_tick_interval
	if poison_remaining <= 0.0:
		poison_tick_clock = 0.0
		poison_tick_damage = 0

func is_poisoned() -> bool:
	return source_523_poisoned or (poison_remaining > 0.0 and poison_tick_damage > 0)

func apply_poison(duration: float, damage: int, interval: float = 1.0) -> void:
	var safe_duration: float = maxf(0.0, duration)
	var safe_interval: float = maxf(0.1, interval)
	var was_poisoned: bool = is_poisoned()
	poison_remaining = maxf(poison_remaining, safe_duration)
	poison_tick_damage = maxi(poison_tick_damage, maxi(1, damage))
	poison_tick_interval = safe_interval
	if not was_poisoned or poison_tick_clock <= 0.0:
		poison_tick_clock = safe_interval
	else:
		poison_tick_clock = minf(poison_tick_clock, safe_interval)
	show_status_text("POISON")

## Every cure ends the poison of a monster's spell too.
func clear_poison() -> void:
	if source_523_poisoned and get_parent() != null and get_parent().get("patch523_npc_spells") != null: get_parent().patch523_npc_spells.cleanse(["poison"])
	poison_remaining = 0.0
	poison_tick_clock = 0.0
	poison_tick_damage = 0

func show_poison_damage(amount: int) -> void:
	_show_combat_text("POISON " + str(amount), Color(0.48, 0.92, 0.38, 1.0), Vector2(-54.0, -118.0))

func _tick_bleed(delta: float) -> void:
	if bleed_remaining <= 0.0 or bleed_tick_damage <= 0:
		return
	var active_delta: float = minf(delta, bleed_remaining)
	bleed_remaining = maxf(0.0, bleed_remaining - delta)
	bleed_tick_clock -= active_delta
	while bleed_tick_clock <= 0.0 and bleed_tick_damage > 0:
		bleed_tick.emit(bleed_tick_damage)
		bleed_tick_clock += bleed_tick_interval
	if bleed_remaining <= 0.0:
		bleed_tick_clock = 0.0
		bleed_tick_damage = 0

func is_bleeding() -> bool:
	return bleed_remaining > 0.0 and bleed_tick_damage > 0

func apply_bleed(duration: float, damage: int, interval: float = 0.75) -> void:
	var safe_duration: float = maxf(0.0, duration)
	var safe_interval: float = maxf(0.1, interval)
	var was_bleeding: bool = is_bleeding()
	bleed_remaining = maxf(bleed_remaining, safe_duration)
	bleed_tick_damage = maxi(bleed_tick_damage, maxi(1, damage))
	bleed_tick_interval = safe_interval
	if not was_bleeding or bleed_tick_clock <= 0.0:
		bleed_tick_clock = safe_interval
	else:
		bleed_tick_clock = minf(bleed_tick_clock, safe_interval)
	show_status_text("BLEED")

func clear_bleed() -> void:
	bleed_remaining = 0.0
	bleed_tick_clock = 0.0
	bleed_tick_damage = 0

func show_bleed_damage(amount: int) -> void:
	_show_combat_text("BLEED " + str(amount), Color(1.0, 0.30, 0.25, 1.0), Vector2(-50.0, -126.0))

func _tick_fear(delta: float) -> void:
	if fear_remaining > 0.0: fear_remaining = maxf(0.0, fear_remaining - delta)

func is_feared() -> bool:
	return fear_remaining > 0.0

## `named`: the effect that brought it already shows its own name.
func apply_fear(duration: float, source_position: Vector2, named: bool = false) -> void:
	if status_immunities.has("fear"): return
	var landed: bool = not is_feared()
	fear_remaining = maxf(fear_remaining, maxf(0.0, duration))
	fear_source_position = source_position
	if is_feared(): cancel_attack()
	touch_vector = Vector2.ZERO
	clear_click_path()
	if landed and is_feared() and not named: show_debuff_name("공포")

func _fear_velocity() -> Vector2:
	var away: Vector2 = global_position - fear_source_position
	if away.length_squared() < 0.01:
		away = Vector2.RIGHT
	return _walk_velocity(away, move_speed) * fear_move_multiplier

func _tick_hold(delta: float) -> void:
	if hold_remaining > 0.0: hold_remaining = maxf(0.0, hold_remaining - delta)

func is_held() -> bool:
	return hold_remaining > 0.0

func apply_hold(duration: float) -> void:
	if status_immunities.has("hold"): return
	var landed: bool = not is_held()
	hold_remaining = maxf(hold_remaining, maxf(0.0, duration))
	velocity = Vector2.ZERO
	touch_vector = Vector2.ZERO
	clear_click_path()
	if landed and is_held(): show_debuff_name("홀드")

func _tick_silence(delta: float) -> void:
	if silence_remaining > 0.0: silence_remaining = maxf(0.0, silence_remaining - delta)

func is_silenced() -> bool:
	return silence_remaining > 0.0 or source_523_spell_blocked

func apply_silence(duration: float) -> void:
	var landed: bool = silence_remaining <= 0.0
	silence_remaining = maxf(silence_remaining, maxf(0.0, duration))
	if is_silenced() and motion.active and motion.attack_style == "magic": cancel_attack()
	if landed and silence_remaining > 0.0: show_debuff_name("사일런스")

func _tick_stun(delta: float) -> void:
	if stun_remaining > 0.0: stun_remaining = maxf(0.0, stun_remaining - delta)

func is_stunned() -> bool:
	return stun_remaining > 0.0 or source_523_stunned

## Controls refused while an equipment self buff lasts (할파스의 투구 램페이지);
## published by enchant_aura523.
var status_immunities: Dictionary = {}

## The name of a control over the head once, when it lands (original BuffClass
## names, see player_debuffs523.gd); a refresh of the same one stays silent.
func apply_stun(duration: float) -> void:
	if status_immunities.has("stun"): return
	var landed: bool = stun_remaining <= 0.0
	stun_remaining = maxf(stun_remaining, maxf(0.0, duration))
	if is_stunned(): cancel_attack()
	velocity = Vector2.ZERO
	touch_vector = Vector2.ZERO
	clear_click_path()
	if landed and stun_remaining > 0.0: show_debuff_name("스턴")

func show_status_text(text_value: String) -> void:
	_show_combat_text(text_value, Color(0.93, 0.78, 0.30, 1.0), Vector2(-45.0, -136.0))

## The name of what stops the character, once when it lands. It uses the layer of
## the numbers over monsters; hits, MISS and GUARD stay without text over the
## player in play (_show_combat_text).
func show_debuff_name(title: String) -> void:
	var host: Node = get_parent()
	if host is TwilightWorld: host.show_combat_number(global_position + Vector2(0.0, -136.0), title, Color(0.93, 0.78, 0.30, 1.0))
	else: show_status_text(title)

func clear_status_effects() -> void:
	stun_remaining = 0.0
	silence_remaining = 0.0
	hold_remaining = 0.0
	fear_remaining = 0.0
	clear_poison()
	clear_bleed()
	velocity = Vector2.ZERO
	touch_vector = Vector2.ZERO
	clear_click_path()

func set_auto_enabled(enabled: bool) -> void:
	auto_enabled = enabled
	auto_toggled.emit(enabled)

func pulse_attack() -> void:
	if is_stunned(): return
	if motion.active: return
	attack_visual_duration = clampf(0.42 / maxf(0.5, attack_speed_multiplier), 0.10, 0.84)
	start_combat_attack(global_position + motion.direction, attack_visual_duration, motion.profile.motion_style)

func _move_on_map(assist: bool = false, steering: Vector2 = Vector2.ZERO) -> void:
	var started: int = FRAME_HITCH.now()
	var controller: Node = get_parent()
	var origin: Vector2 = global_position
	assist = assist and not velocity.is_zero_approx()
	if steering == Vector2.ZERO or not assist: MOVE_STOP.released()
	if not assist or (_detour_last_position.is_finite() and _detour_last_position != origin) \
		or (_detour_steering != steering and _detour_steering.dot(steering) < 0.95):
		_reset_obstacle_detour()
	_detour_steering = steering if assist else Vector2.ZERO
	if steering == Vector2.ZERO and _detour_outrun(): _reset_obstacle_detour()
	var detouring: bool = has_active_obstacle_detour()
	if detouring: velocity = _obstacle_detour_velocity(steering != Vector2.ZERO)
	var desired: Vector2 = velocity
	if is_instance_valid(controller) and controller.has_method("constrain_original_motion"):
		controller.constrain_original_motion(self)
	move_and_slide()
	if assist:
		_detour_last_position = global_position
		_detour_retry = maxf(0.0, _detour_retry - physics_delta)
		var moved: Vector2 = global_position - origin
		var blocked: bool = moved.dot(desired) < desired.length_squared() * physics_delta * PATH_PROGRESS.STALL_SHARE
		if steering != Vector2.ZERO: MOVE_STOP.observe(self, controller.get("field_map") if is_instance_valid(controller) else null, steering, moved, physics_delta)
		if detouring:
			if global_position.distance_to(_detour_points[0]) <= DETOUR_POINT_EPSILON:
				_detour_points.remove_at(0)
			elif blocked or desired.is_zero_approx():
				_detour_points.clear()
				_detour_retry = DETOUR_RETRY_SECONDS
		elif blocked and _detour_retry <= 0.0:
			_detour_points = _find_obstacle_detour(desired.normalized(), steering == Vector2.ZERO)
			_detour_path_index = path_index
			_detour_retry = DETOUR_RETRY_SECONDS
	FRAME_HITCH.detail("player.move", started)

func has_active_obstacle_detour() -> bool:
	return not _detour_points.is_empty()

## Validate the legs the route walker would actually take. A diagonal sight
## ray can be clear even when the player's foot hits the corner on a cell leg.
func can_resume_pursuit(target: Vector2) -> bool:
	var from: Vector2 = global_position
	var leg: Dictionary = _route_cell_leg_to(target)
	if not leg.is_empty():
		var turn: Vector2 = from + leg.direction * leg.length
		if not _detour_leg_clear(from, turn): return false
		if turn.distance_to(target) <= DETOUR_POINT_EPSILON: return true
		from = turn
	return _detour_leg_clear(from, target)

func _reset_obstacle_detour() -> void:
	_detour_points.clear()
	_detour_steering = Vector2.ZERO
	_detour_last_position = Vector2.INF
	_detour_retry = 0.0

## A detour leads round a blocker to one route point. Once the route has gone on
## to the next point and the way there is open, the rest of the detour leads
## away from it: the player walked on to the detour's end and straight back
## (user report "이동할때 앞으로 갔다 뒤로 갔다"; a refused cell corner is enough).
var _detour_path_index: int = -1
func _detour_outrun() -> bool:
	return not _detour_points.is_empty() and path_index != _detour_path_index and path_index < click_path.size() \
		and _detour_leg_clear(global_position, click_path[path_index])

func _obstacle_detour_velocity(manual: bool) -> Vector2:
	var leg: Vector2 = _detour_points[0] - global_position
	var speed: float = _walk_velocity(leg, move_speed if manual else click_move_speed).length()
	var step: Vector2 = leg.limit_length(speed * physics_delta)
	if not _detour_leg_clear(global_position, global_position + step): return Vector2.ZERO
	return step / maxf(physics_delta, 0.001)

func _detour_leg_clear(from: Vector2, to: Vector2) -> bool:
	if _route_has_field() and not _route_line_clear(from, to): return false
	var foot: Transform2D = global_transform
	foot.origin = from
	return not test_move(foot, to - from, null, safe_margin)

func _find_obstacle_detour(heading: Vector2, routed: bool) -> PackedVector2Array:
	var origin: Vector2 = global_position
	var coordinates: Object = _route_coordinates()
	var forward: Vector2 = heading * 32.0
	var sideways: Vector2 = forward.orthogonal()
	if coordinates != null:
		# Sideways in the source grid is a legal cell heading on the diamond.
		var bx: Vector2 = coordinates.basis_x
		var by: Vector2 = coordinates.basis_y
		var grid := Vector2(heading.cross(by), bx.cross(heading)) * signf(bx.cross(by))
		var step: Vector2 = (grid / maxf(absf(grid.x), absf(grid.y))).round()
		forward = bx * step.x + by * step.y
		sideways = bx * step.y - by * step.x
	var room_in_steps: float = DETOUR_FORWARD_STEPS[0]
	if routed:
		# A short last leg can still make progress around a small blocker.
		# Probe only up to the current waypoint, even inside half a cell.
		var remaining: float = (click_path[path_index] - origin).dot(heading)
		if remaining <= DETOUR_POINT_EPSILON: return PackedVector2Array()
		room_in_steps = remaining / forward.length()
	# M79 checks candidates in order and takes the first legal one. The local
	# half/whole-cell offsets are TWILIGHT's choice. Probe the way forward too
	# so held input cannot carry the player sideways along a continuous wall.
	for fraction: float in [0.5, 1.0]:
		for side: float in [1.0, -1.0]:
			var turn: Vector2 = origin + sideways * fraction * side
			if not _detour_leg_clear(origin, turn): continue
			# A narrow blocker may extend past the first return point. Try
			# farther exits only while the same side lane stays open.
			for steps: float in DETOUR_FORWARD_STEPS:
				var advance: Vector2 = forward * minf(steps, room_in_steps)
				var passed: Vector2 = turn + advance
				if not _detour_leg_clear(turn, passed): break
				if not routed: return PackedVector2Array([turn])
				var rejoin: Vector2 = origin + advance
				if _detour_leg_clear(passed, rejoin): return PackedVector2Array([turn, passed, rejoin])
				if steps >= room_in_steps: break
	return PackedVector2Array()

func set_manual_click_path(points: PackedVector2Array, target: Vector2) -> void:
	set_click_path(points, target)
	manual_navigation = not points.is_empty()

func set_auto_roam_path(target: Vector2) -> void:
	set_click_path(PackedVector2Array([target]), target)
	auto_roaming_navigation = true

func has_manual_movement() -> bool:
	if manual_navigation and path_index < click_path.size(): return true
	var ui_blocks: bool = get_parent().get("hud") != null and get_parent().hud.has_method("blocks_keyboard_input") and get_parent().hud.blocks_keyboard_input()
	if touch_vector.length_squared() > 0.01 and not (ui_blocks and _stick_blocked()): return true
	return not ui_blocks and Input.get_vector("move_left", "move_right", "move_up", "move_down").length_squared() > 0.01

## Asked only when the HUD blocks the keys: whether that stops the stick too.
func _stick_blocked() -> bool:
	var hud: Node = get_parent().hud
	return touch_vector.length_squared() > 0.01 and (not hud.has_method("blocks_stick_input") or hud.blocks_stick_input())

## A charged 매지컬 샷 (18004) is paid and about to leave: the walk waits for it
## instead of canceling it, as it cancels every other attack.
func _firing_charged_shot() -> bool:
	if not motion.active: return false
	var action: Variant = get_parent().get("pending_attack")
	return action is Dictionary and action.has("original_skill") and action.original_skill.has("charged523")


