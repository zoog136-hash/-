extends RefCounted
class_name TwilightActorMotion

const PROFILE = preload("res://scripts/animation/animation_profile.gd")
const TRANSFORM_MOVEMENT_SCOPE = preload("res://scripts/animation/transformation_movement_scope.gd")
const FRAME_REGISTRATION = preload("res://scripts/animation/reviewed_frame_registration.gd")
const CLASS_DIRECTIONS = ["walk_down", "walk_up", "walk_left", "walk_right"]
const SHEET_DIRECTIONS = ["dir_down", "dir_up", "dir_left", "dir_right"]
signal strike(sequence: int)
signal cancelled(sequence: int)

var profile: PROFILE = PROFILE.new()
var state: String = "idle"
var direction: Vector2 = Vector2.DOWN
var facing8: int = 2 # clockwise: E, SE, S, SW, W, NW, N, NE
var facing4: int = 0 # legacy D,U,L,R
var sequence: int = 0
var attack_elapsed: float = 0.0
var attack_duration: float = 0.0
var attack_hit_ratio: float = 0.44
var attack_style: String = "slash"
var player_controlled: bool = false # set by the player only, never by monster motions
var weapon_variant: String = "" # visual only; the existing style still owns hit timing
var released: bool = false
var active: bool = false
# Preserve the release pose until a renderer samples it, even if a tick crosses recovery.
var impact_pose_pending: bool = false
var _impact_pose_age: float = 0.0
var presenting_attack: bool:
	get: return active or impact_pose_pending
var reduced_motion: bool = false
var dead: bool = false
var death_clock: float = 0.0
var hit_clock: float = 0.0
var turn_clock: float = 0.0
var gait: float = 0.0
var idle_clock: float = 0.0
var visual_hold: float = 0.0
var visual_progress: float = 0.0
var move_ratio: float = 0.0
## Travel-free time kept in the current walk/run (see advance): three 60 Hz
## physics steps, below one frame of the original walk (2 ticks at 36 fps,
## 0.056 s), so a real stop still shows idle within that frame.
const MOVE_GAP_SECONDS: float = 0.05
var move_gap_clock: float = 0.0
var locomotion_weight: float = 0.0
var stride_phase: float = 0.0
var hit_direction: Vector2 = Vector2.ZERO
var hit_strength: float = 1.0
var action_role: String = ""
var hit_duration: float = 0.085
# Authored hit playback has its own visual envelope. The existing reaction,
# tint, physics and combat clocks retain their original short duration.
var _native_hit_clock: float = 0.0
var _native_hit_duration: float = 0.0
var _native_hit_profile: PROFILE = null
var _native_hit_source: SpriteFrames = null
var state_clock: float = 0.0
var frame_source: SpriteFrames = null # optional authored frames for an existing Sprite2D
var _tracks: Dictionary = {}
var _track_source: SpriteFrames = null
var _resolved_profile: PROFILE = null
var _resolved_state: String = ""
var _resolved_facing: int = -1
var _resolved_facing4: int = -1
var _resolved_key: String = ""
var _resolved_role: String = "legacy"
var _resolved_frame_index: int = 0
var _resolved_directional: bool = false
var _legacy_frames: bool = false

func _set_state(value: String, delta: float = 0.0) -> void:
	state_clock = state_clock + delta if state == value else 0.0
	state = value

func face(vector: Vector2) -> void:
	if dead or vector.length_squared() < 0.01: return
	var next: int = posmod(int(round(vector.angle() / (PI / 4.0))), 8)
	if next != facing8: turn_clock = 0.09
	facing8 = next
	direction = vector.normalized()
	if absf(vector.x) > absf(vector.y):
		facing4 = 2 if vector.x < 0.0 else 3
	else:
		facing4 = 1 if vector.y < 0.0 else 0

## While walking or running, a new heading must hold for FACING_SETTLE_SECONDS
## before the actor turns: a cell corner of an original 523 route can give one
## physics step along another heading (diagonal, one straight step, diagonal),
## which drew one frame of another direction's sprite and turned back (user
## report 2026-12-10 "방향 전환 시 프레임이 튐"; current523_walk_jitter_test
## auto pursuit A-B-A facing). Starting to move, attacks and stops turn at once.
const FACING_SETTLE_SECONDS: float = 0.03
var _pending_facing: int = -1
var _pending_facing_clock: float = 0.0
func face_moving(vector: Vector2, delta: float) -> void:
	if dead or vector.length_squared() < 0.01: return
	var next: int = posmod(int(round(vector.angle() / (PI / 4.0))), 8)
	if next == facing8 or not state in ["walk", "run"]:
		_pending_facing = -1
		face(vector)
		return
	if next != _pending_facing:
		_pending_facing = next
		_pending_facing_clock = 0.0
	_pending_facing_clock += maxf(0.0, delta)
	if _pending_facing_clock >= FACING_SETTLE_SECONDS:
		_pending_facing = -1
		face(vector)

func begin_attack(total: float, aim: Vector2, style: String = "", marker: float = -1.0) -> int:
	if dead: return -1
	var previous_sequence: int = sequence
	cancel_attack()
	# A cancellation subscriber may kill this actor or start a replacement action.
	if dead or sequence != previous_sequence: return -1
	_clear_native_hit_presentation()
	face(aim)
	sequence += 1
	attack_elapsed = 0.0
	attack_duration = maxf(0.06, total)
	attack_style = profile.motion_style if style.is_empty() else style
	weapon_variant = ""
	action_role = ""
	invalidate_pose()
	attack_hit_ratio = clampf(profile.attack_hit_ratio if marker < 0.0 else marker, 0.1, 0.85)
	active = true
	released = false
	visual_hold = 0.0
	visual_progress = 0.0
	state_clock = 0.0
	state = "attack"
	return sequence

func invalidate_pose() -> void:
	# A different weapon/cast can begin in the same state and facing direction.
	_resolved_state = ""

static func presentation_seconds(frames: SpriteFrames, role: String, fallback: float) -> float:
	if frames == null: return fallback
	for key: String in frames.get_animation_names():
		if key == role or key.begins_with(role + "_"):
			var weight: float = 0.0
			for index: int in range(frames.get_frame_count(key)):
				weight += frames.get_frame_duration(key, index)
			return clampf(weight / maxf(1.0, frames.get_animation_speed(key)), 0.1, 2.0)
	return fallback

func cancel_attack() -> void:
	var was_active: bool = active
	var cancelled_sequence: int = sequence
	# Commit cancellation before notifying subscribers; they may cancel again or die.
	active = false
	impact_pose_pending = false
	attack_duration = 0.0
	attack_elapsed = 0.0
	visual_hold = 0.0
	if not dead: _set_state("idle")
	if was_active: cancelled.emit(cancelled_sequence)

func _clear_native_hit_presentation() -> void:
	_native_hit_clock = 0.0
	_native_hit_duration = 0.0
	_native_hit_profile = null
	_native_hit_source = null

func _native_hit_presenting() -> bool:
	return _native_hit_clock > 0.0 and _native_hit_profile == profile and _native_hit_source == _track_source

static func _has_authored_hit_presentation(frames: SpriteFrames, key: String) -> bool:
	if bool(frames.get_meta("twilight_native_locomotion_staging", false)): return true
	# Reviewed production sets retain source-timed hit presentation after their
	# staging tag is removed. Registration does not activate an optional set.
	var registrations: Variant = frames.get_meta(FRAME_REGISTRATION.META, {})
	if not registrations is Dictionary: return false
	var track: Variant = registrations.get(key)
	if not track is Dictionary or track.get("semantic_review") != "PASS": return false
	var poses: Variant = track.get("frames")
	return poses is Array and poses.size() == frames.get_frame_count(key)

func react(critical: bool = false, incoming: Vector2 = Vector2.ZERO) -> void:
	if dead: return
	# Repeated hits replace a bounded envelope, never accumulate displacement.
	hit_duration = 0.13 if critical else 0.085
	hit_clock = hit_duration
	hit_strength = 1.45 if critical else 1.0
	hit_direction = incoming.normalized() if incoming.length_squared() > 0.001 else -direction
	# Pose freeze only: physics, cooldowns and attack markers are never paused.
	visual_hold = 0.028 if critical and not reduced_motion else 0.0
	_clear_native_hit_presentation()
	# Form setup resolves this cache before damage can request an authored hit.
	if _track_source != null and _resolved_profile == profile:
		var key: String = "hit_" + str(facing8)
		if _track_source.has_animation(key) and _track_source.get_frame_count(key) > 0 and _has_authored_hit_presentation(_track_source, key):
			_native_hit_duration = maxf(hit_duration, presentation_seconds(_track_source, key, hit_duration))
			_native_hit_clock = _native_hit_duration
			_native_hit_profile = profile
			_native_hit_source = _track_source

func die() -> void:
	if dead: return
	dead = true
	_clear_native_hit_presentation()
	death_clock = 0.0
	state_clock = 0.0
	state = "death"
	cancel_attack()

func advance(delta: float, real_velocity: Vector2) -> void:
	delta = maxf(0.0, delta)
	if impact_pose_pending:
		_impact_pose_age += delta
		# Offscreen actors may never be sampled; do not replay an old strike on return.
		if _impact_pose_age > 0.2: impact_pose_pending = false
	idle_clock += delta
	hit_clock = maxf(0.0, hit_clock - delta)
	if _native_hit_profile != null and _native_hit_profile != profile:
		_clear_native_hit_presentation()
	_native_hit_clock = maxf(0.0, _native_hit_clock - delta)
	turn_clock = maxf(0.0, turn_clock - delta)
	visual_hold = maxf(0.0, visual_hold - delta)
	if dead:
		death_clock += delta
		_set_state("death" if death_clock < profile.death_duration else "corpse", delta)
		return
	move_ratio = real_velocity.length() / maxf(1.0, profile.reference_speed)
	locomotion_weight = move_toward(locomotion_weight, minf(move_ratio, 1.5) if not active else 0.0, delta * 12.0)
	var cadence: float = profile.movement_fps
	if not is_equal_approx(profile.movement_cadence_width_ratio, 1.0) and real_velocity.length_squared() > 0.001:
		var movement_direction := real_velocity.normalized()
		var stride_scale := Vector2(movement_direction.x * profile.movement_cadence_width_ratio, movement_direction.y).length()
		cadence /= maxf(0.1, stride_scale)
	gait += delta * cadence * move_ratio
	if active:
		var advancing_sequence: int = sequence
		var struck_this_tick: bool = false
		attack_elapsed += delta
		if visual_hold <= 0.0:
			var p: float = minf(1.0, attack_elapsed / attack_duration)
			var speed: float = clampf(profile.attack_animation_speed, 0.25, 4.0)
			# Speed changes pose easing inside each phase, preserving the marker and cadence.
			if p < attack_hit_ratio:
				visual_progress = attack_hit_ratio * (1.0 - pow(1.0 - p / attack_hit_ratio, speed))
			else:
				visual_progress = attack_hit_ratio + (1.0 - attack_hit_ratio) * (1.0 - pow(1.0 - (p - attack_hit_ratio) / (1.0 - attack_hit_ratio), speed))
		if not released and attack_elapsed >= attack_duration * attack_hit_ratio:
			# Receiving a critical just before this marker may freeze the windup pose.
			# The strike pose must still catch up without delaying gameplay clocks.
			visual_progress = attack_hit_ratio
			released = true # mark before signal: reentrant handlers cannot double-hit
			struck_this_tick = true
			impact_pose_pending = true
			_impact_pose_age = 0.0
			strike.emit(advancing_sequence)
			# Signal handlers can kill, cancel, or replace this action synchronously.
			if dead or not active or sequence != advancing_sequence: return
		if active and attack_elapsed >= attack_duration:
			active = false
		if active:
			_set_state("attack" if struck_this_tick or attack_elapsed < attack_duration * maxf(0.7, attack_hit_ratio) else "recovery", delta)
			return
	if impact_pose_pending:
		_set_state("attack")
		return
	if _native_hit_presenting():
		# Display the real hit without stopping movement or delaying an attack.
		_set_state("hit", delta)
		return
	if move_ratio > 0.01:
		face_moving(real_velocity, delta)
		move_gap_clock = 0.0
		_set_state("run" if not TRANSFORM_MOVEMENT_SCOPE.requires_walk(profile.profile_id) or move_ratio > 1.12 or (profile.reference_speed >= 180.0 and move_ratio >= 0.92) else "walk", delta)
	elif state in ["walk", "run"] and move_gap_clock + delta <= MOVE_GAP_SECONDS:
		# A route point, a new auto path or a cell corner can leave one
		# physics step without travel while the actor keeps walking (auto
		# hunt: one idle step every route leg). That step showed the breath
		# pose for a frame and restarted the walk loop at frame 0 (user
		# report 2026-12-10, transforms "튀어 보임" in manual and AUTO moves).
		move_gap_clock += delta
		_set_state(state, delta)
	elif hit_clock > 0.0:
		_set_state("hit", delta)
	else:
		_set_state("turn" if turn_clock > 0.0 else "idle", delta)

## apply() for a sprite without a picture that nobody sees: what the pose means
## for the clocks and the impact, without placing the sprite.
func sample_hidden() -> void:
	if impact_pose_pending and not dead:
		visual_progress = attack_hit_ratio
		_set_state("attack")
	stride_phase = gait * TAU / 6.0
	impact_pose_pending = false

func apply(sprite: Node2D, base_scale: Vector2) -> void:
	FRAME_REGISTRATION.restore_offset(sprite)
	if not is_instance_valid(sprite): return
	sprite.self_modulate = profile.color_tint
	if impact_pose_pending and not dead:
		visual_progress = attack_hit_ratio
		_set_state("attack")
	var source: SpriteFrames = (sprite as AnimatedSprite2D).sprite_frames if sprite is AnimatedSprite2D else frame_source
	# Uniform class sheets already use the legacy clock below. Once identified,
	# avoid a second authored-track resolution for every actor/tick.
	var legacy_class: bool = source != null and source == _track_source and _resolved_profile == profile and _legacy_frames and profile.layout == "class5"
	if source != null and not legacy_class: _resolve_frames(source)
	var stride_frames: int = 6
	if legacy_class: stride_frames = maxi(2, source.get_frame_count(CLASS_DIRECTIONS[facing4]))
	elif source != null and source.has_animation(_resolved_key): stride_frames = maxi(2, source.get_frame_count(_resolved_key))
	stride_phase = gait * TAU / float(stride_frames)
	# Local atlas/native limb motion already supplies the stride and swing.
	# Only a small root accent is needed; avoid double bouncing/rotating art.
	var authored: bool = source != null and _resolved_role != "legacy" and profile.layout != "class5"
	var weight: float = profile.authored_motion_weight if authored else 1.0
	var bob: float = 0.0
	var stretch: Vector2 = Vector2.ONE
	var lean: float = 0.0
	var offset: Vector2 = Vector2.ZERO
	if dead:
		var fall: float = clampf(death_clock / 0.35, 0.0, 1.0)
		# Authored death art supplies the fall and holds its terminal pose.
		if source == null or _resolved_role not in ["death", "corpse"]:
			lean = fall * profile.death_tilt * (-1.0 if direction.x < 0.0 else 1.0)
			offset.y = 9.0 * fall
			stretch = Vector2(1.0, 1.0 - fall * 0.2)
	else:
		var breath: float = sin(idle_clock * 2.5)
		bob = breath * (maxf(1.2, profile.idle_amplitude) if profile.floating else profile.idle_amplitude) * weight
		stretch.y = 1.0 + breath * 0.003 * weight
		if locomotion_weight > 0.001 and not presenting_attack:
			var stride: float = sin(stride_phase)
			var footfall: float = absf(stride)
			var running: bool = state == "run"
			bob -= footfall * profile.stride_bob * (1.45 if running else 1.0) * locomotion_weight * weight
			lean = stride * profile.stride_lean * locomotion_weight * weight
			if running and not profile.floating:
				stretch = Vector2(1.0 + footfall * .012 * weight, 1.0 - footfall * .016 * weight)
		if presenting_attack:
			var p: float = visual_progress
			# The three non-overlapping envelopes need only one smoothstep.
			var anticipation: float = 0.0
			var impact: float = 0.0
			var release_start: float = attack_hit_ratio * 0.72
			if p < release_start:
				anticipation = smoothstep(0.0, release_start, p)
			elif p < attack_hit_ratio:
				impact = smoothstep(release_start, attack_hit_ratio, p)
				anticipation = 1.0 - impact
			else:
				impact = 1.0 - smoothstep(attack_hit_ratio, 1.0, p)
			match attack_style:
				"bow":
					offset = direction * (-3.0 * anticipation + 2.0 * impact)
					stretch = Vector2(1.0 - anticipation * 0.025 * weight, 1.0)
				"magic":
					bob -= (anticipation * 2.0 + impact) * weight
					stretch = Vector2.ONE * (1.0 + anticipation * 0.018 * weight)
				"heavy":
					lean = (-anticipation * 0.075 + impact * 0.09) * signf(direction.x if absf(direction.x) > 0.1 else 1.0)
					offset = direction * (-anticipation * 3.0 + impact * 6.0)
				_:
					offset = direction * (-anticipation * 2.0 + impact * (7.0 if attack_style == "thrust" else 4.0))
					lean = (-anticipation * .04 + impact * .055) * signf(direction.x if absf(direction.x) > 0.1 else 1.0)
			offset *= weight * profile.attack_recoil
			lean *= weight * profile.attack_recoil
			if not weapon_variant.is_empty():
				match weapon_variant:
					"단검": offset *= .65; lean *= .7
					"창", "체인소드": offset *= 1.2; lean *= .5
					"도끼": lean *= 1.25
					"둔기": offset *= .8; bob += impact * 1.5 * weight
					"양손검", "그레이트소드": lean *= 1.1
					"총", "라이플", "핸드캐넌", "권총": offset = -direction * impact * 3.0 * weight
		if hit_clock > 0.0:
			var recoil: float = sin((hit_clock / hit_duration) * PI * 0.5) * profile.hit_recoil * hit_strength
			offset += hit_direction * recoil
	if reduced_motion:
		bob = 0.0
		stretch = Vector2.ONE
		lean = 0.0
		offset = Vector2.ZERO
	var anchor: Vector2 = profile.sprite_offset
	# Rotate/scale around the established foot anchor, never the collision body.
	sprite.scale = base_scale * stretch
	sprite.rotation = lean
	sprite.position = (anchor * stretch).rotated(lean) + offset + Vector2(0, bob)
	var tint: Color = Color(1.45, 0.8, 0.7) if hit_clock > 0.0 else Color.WHITE
	if dead and (source == null or _resolved_role not in ["death", "corpse"]):
		tint.a = 1.0 - clampf((death_clock - maxf(0.55, profile.death_duration)) / 0.45, 0.0, 1.0)
	sprite.modulate = tint
	if sprite is AnimatedSprite2D:
		apply_frames(sprite)
	elif sprite is Sprite2D:
		if frame_source != null: apply_frames(sprite)
		else: (sprite as Sprite2D).flip_h = direction.x < -0.1
	# Some newly authored actions have different source pixel resolutions. Their
	# proportional virtual canvases retain the same world-space foot and size,
	# without resampling or overwriting either original sheet. Existing packs
	# have no such metadata and keep their exact previous scale.
	if source != null and source.has_meta("twilight_canvas_size") and (sprite is Sprite2D or sprite is AnimatedSprite2D):
		var reference_canvas: Vector2 = source.get_meta("twilight_canvas_size")
		var pose: Texture2D = (sprite as Sprite2D).texture if sprite is Sprite2D else source.get_frame_texture((sprite as AnimatedSprite2D).animation, (sprite as AnimatedSprite2D).frame)
		if pose != null and reference_canvas.x > 0. and reference_canvas.y > 0. and pose.get_width() > 0 and pose.get_height() > 0:
			sprite.scale *= reference_canvas / pose.get_size()
	FRAME_REGISTRATION.apply(sprite, source, _resolved_key, _resolved_frame_index, base_scale)
	impact_pose_pending = false

func _available_death_key(frames: SpriteFrames, requested: int) -> String:
	# Keep existing directional art; only missing views share the S source.
	var directions: Array[int] = [requested, 2]
	for distance: int in range(1, 5):
		directions.append(posmod(requested + distance, 8))
		directions.append(posmod(requested - distance, 8))
	for index: int in directions:
		var key := "death_" + str(index)
		if frames.has_animation(key) and frames.get_frame_count(key) > 0:
			return key
	return ""

func _resolve_frames(frames: SpriteFrames) -> void:
	if _track_source != frames or _resolved_profile != profile:
		_clear_native_hit_presentation()
		_track_source = frames
		_tracks.clear()
		_resolved_state = ""
		_legacy_frames = profile.frames_path.is_empty() and profile.animation_names.is_empty() and bool(frames.get_meta("twilight_generated_sheet", false))
	if _resolved_profile == profile and _resolved_state == state and _resolved_facing == facing8 and _resolved_facing4 == facing4: return
	_resolved_profile = profile
	_resolved_state = state
	_resolved_facing = facing8
	_resolved_facing4 = facing4
	_resolved_key = ""
	_resolved_role = "legacy"
	_resolved_directional = false
	var shot := player_controlled and presenting_attack and attack_style == "bow" and state in ["attack","recovery"]
	if not shot and bool(frames.get_meta("twilight_native_locomotion_staging", false)):
		# Movement/combat retain exact views. Death alone may reuse a real
		# existing source under the user's new-source-only S policy.
		# Recovery/corpse continue attack/death; a stationary turn presents the
		# actual idle at its new facing. None creates a new authored track.
		var native_role: String = "attack" if state == "recovery" else ("death" if state == "corpse" else ("idle" if state == "turn" else state))
		var native_key: String = native_role + "_" + str(facing8)
		# New monster art has RUN and intentionally no new WALK. Preserve a
		# real existing WALK; otherwise present the same-facing authored RUN
		# while movement speed still controls its cadence and world position.
		if native_role == "walk" and profile.profile_id.begins_with("monster:") and not frames.has_animation(native_key):
			var running_key: String = "run_" + str(facing8)
			if frames.has_animation(running_key) and frames.get_frame_count(running_key) > 0:
				native_role = "run"
				native_key = running_key
		if native_role == "death":
			native_key = _available_death_key(frames, facing8)
		_resolved_role = "unavailable"
		if frames.has_animation(native_key) and frames.get_frame_count(native_key) > 0:
			_resolved_key = native_key
			_resolved_role = native_role
			_resolved_directional = true
		return
	var roles: Array[String] = [state]
	if presenting_attack and state in ["attack", "recovery"]:
		if attack_style == "bow": roles.push_front("ranged_attack")
		elif attack_style == "magic": roles.push_front("cast")
		if not action_role.is_empty(): roles.push_front(action_role)
	match state:
		"walk":
			if profile.profile_id.begins_with("monster:"): roles.append("run")
		"recovery": roles.append("attack")
		"run": roles.append("walk")
		"turn": roles.append("idle")
		"corpse":
			# Monsters hold their authored death pose as the corpse. Reused
			# transform sets also carry corpse_N copies; the death track keeps
			# the death role and its terminal-frame hold.
			if profile.profile_id.begins_with("monster:"): roles.push_front("death")
			else: roles.append("death")
		"float", "energy", "equip", "unequip", "activate", "summon", "despawn": roles.append("idle")
	if shot: roles.assign(["ranged_attack", "idle"])
	for role: String in roles:
		var candidates: Array[String] = [str(profile.animation_names.get(role + ":" + str(facing8), "")),
			str(profile.animation_names.get(role, "")), role + "_" + str(facing8),
			role + ["_down", "_up", "_left", "_right"][facing4], role]
		for index: int in range(candidates.size()):
			var key: String = candidates[index]
			if not key.is_empty() and frames.has_animation(key) and frames.get_frame_count(key) > 0:
				_resolved_key = key
				_resolved_role = role
				_resolved_directional = index in [0, 2, 3]
				return
		if role == "death":
			var shared_death := _available_death_key(frames, facing8)
			if not shared_death.is_empty():
				_resolved_key = shared_death
				_resolved_role = "death"
				_resolved_directional = true
				return
	if shot:
		# A directional resting pose is safe. Never pick the first available
		# animation (which may be a slash) for an absent ranged track.
		var still: String = "still"
		match profile.layout:
			"class5": still = CLASS_DIRECTIONS[facing4]
			"directional4": still = SHEET_DIRECTIONS[facing4]
			"directional8": still = "dir_" + str(facing8)
		if frames.has_animation(still) and frames.get_frame_count(still) > 0: _resolved_key = still
		return
	# Keep existing class/directional/single-image art as the final fallback.
	match profile.layout:
		"class5":
			_resolved_key = "attack" if presenting_attack else CLASS_DIRECTIONS[facing4]
			_resolved_role = "attack" if presenting_attack else "legacy"
		"directional4": _resolved_key = SHEET_DIRECTIONS[facing4]
		"directional8": _resolved_key = "dir_" + str(facing8)
		_: _resolved_key = "still"
	if not frames.has_animation(_resolved_key) or frames.get_frame_count(_resolved_key) == 0:
		_resolved_key = ""
		# An incomplete optional set still needs a visible pose, never a stale attack.
		for key: String in frames.get_animation_names():
			if frames.get_frame_count(key) > 0:
				_resolved_key = key
				break

func _track(frames: SpriteFrames, key: String) -> Dictionary:
	if _tracks.has(key): return _tracks[key]
	var ends: PackedFloat64Array = PackedFloat64Array([0.0])
	for index: int in range(frames.get_frame_count(key)):
		ends.append(ends[-1] + maxf(0.001, frames.get_frame_duration(key, index)))
	var result: Dictionary = {"ends":ends, "count":ends.size() - 1,
		"fps":maxf(0.001, frames.get_animation_speed(key)), "loop":frames.get_animation_loop(key)}
	if key.begins_with("recovery_") or key.begins_with("corpse_"):
		var declared: Variant = profile.get_meta("twilight_explicit_role_timeline_aliases", {})
		var source_role: String = "recovery" if key.begins_with("recovery_") else "corpse"
		var target_role: String = "attack" if source_role == "recovery" else "death"
		if declared is Dictionary and str(declared.get(source_role, "")) == target_role:
			var target_key: String = target_role + key.trim_prefix(source_role)
			var same_timeline: bool = frames.has_animation(target_key) and frames.get_frame_count(target_key) == int(result.count) and frames.get_animation_speed(target_key) == frames.get_animation_speed(key) and frames.get_animation_loop(target_key) == frames.get_animation_loop(key)
			if same_timeline:
				for phase: int in range(int(result.count)):
					if frames.get_frame_texture(key, phase) != frames.get_frame_texture(target_key, phase) or frames.get_frame_duration(key, phase) != frames.get_frame_duration(target_key, phase):
						same_timeline = false
						break
			if same_timeline:
				result["clock_role"] = target_role
	_tracks[key] = result
	return result

func _weighted_frame(track: Dictionary, progress: float, first: int = 0, last: int = -1) -> int:
	var ends: PackedFloat64Array = track.ends
	if last < 0: last = int(track.count) - 1
	first = clampi(first, 0, last)
	var point: float = lerpf(ends[first], ends[last + 1], clampf(progress, 0.0, 1.0))
	# Small authored sequences use a binary search without per-frame allocations.
	var low: int = first
	var high: int = last
	while low < high:
		var middle: int = (low + high) / 2
		if point < ends[middle + 1]: high = middle
		else: low = middle + 1
	return low

func apply_frames(sprite: Node2D) -> void:
	var frames: SpriteFrames = (sprite as AnimatedSprite2D).sprite_frames if sprite is AnimatedSprite2D else frame_source
	if frames == null: return
	if _track_source != frames or _resolved_profile != profile:
		_clear_native_hit_presentation()
		_track_source = frames
		_resolved_profile = profile
		_tracks.clear()
		_resolved_state = ""
		_legacy_frames = profile.frames_path.is_empty() and profile.animation_names.is_empty() and bool(frames.get_meta("twilight_generated_sheet", false))
	if _legacy_frames:
		_apply_legacy_frames(sprite, frames)
		return
	_resolve_frames(frames)
	var key: String = _resolved_key
	# A partial native library must never invent an unavailable role/direction
	# or send an invalid animation name to the sprite during a form switch.
	if key.is_empty() or not frames.has_animation(key) or frames.get_frame_count(key) == 0: return
	var track: Dictionary = _track(frames, key)
	var count: int = track.count
	var frame_value: int = 0
	var clock_role: String = str(track.get("clock_role", _resolved_role))
	var source_timed: bool = frames.has_meta("twilight_source_tracks")
	if source_timed and presenting_attack and clock_role in ["attack", "ranged_attack", "cast", "special"]:
		# Fit the whole source timeline to the existing combat interval, retaining
		# every relative duration. The authoritative strike clock is untouched.
		frame_value = _weighted_frame(track, attack_elapsed / maxf(.001, attack_duration))
	elif presenting_attack and clock_role in ["attack", "ranged_attack", "cast", "special"]:
		var marker_frame: int = clampi(profile.hit_frame_for(clock_role), 0, count - 1)
		if visual_progress < attack_hit_ratio:
			frame_value = _weighted_frame(track, visual_progress / attack_hit_ratio, 0, maxi(0, marker_frame - 1))
		else:
			frame_value = _weighted_frame(track, (visual_progress - attack_hit_ratio) / (1.0 - attack_hit_ratio), marker_frame)
	elif presenting_attack and clock_role == "recovery":
		var start: float = maxf(0.7, attack_hit_ratio)
		frame_value = _weighted_frame(track, (attack_elapsed / attack_duration - start) / (1.0 - start))
	elif dead and clock_role == "death":
		frame_value = _weighted_frame(track, death_clock / maxf(.01, profile.death_duration))
	elif clock_role == "hit":
		var hit_progress: float = 1.0 - _native_hit_clock / _native_hit_duration if _native_hit_presenting() else 1.0 - hit_clock / hit_duration
		frame_value = _weighted_frame(track, hit_progress)
	elif move_ratio > 0.01 and not presenting_attack and clock_role in ["walk", "run", "legacy"]:
		# Explicit variable-pose locomotion keeps its authored duration sum.
		# This opt-in does not change attack, reaction or gameplay clocks.
		if source_timed or bool(frames.get_meta("twilight_weighted_locomotion_durations", false)):
			var ends: PackedFloat64Array = track.ends
			frame_value = _weighted_frame(track, fposmod(gait, ends[-1]) / ends[-1])
		else:
			frame_value = _weighted_frame(track, fposmod(gait, float(count)) / float(count))
	elif clock_role != "legacy":
		var ends: PackedFloat64Array = track.ends
		var progress: float = state_clock * float(track.fps) / ends[-1]
		frame_value = _weighted_frame(track, fposmod(progress, 1.0) if track.loop else minf(progress, 1.0))
	var mirrored: bool = profile.layout == "still" and not _resolved_directional and direction.x < -0.1
	_resolved_frame_index = frame_value
	if profile.layout == "class5" and presenting_attack and not _resolved_directional: mirrored = facing4 == 2
	if sprite is AnimatedSprite2D:
		var animated: AnimatedSprite2D = sprite as AnimatedSprite2D
		if animated.animation != key: animated.animation = key
		if animated.is_playing(): animated.pause() # one authoritative clock
		animated.flip_h = mirrored
		if animated.frame != frame_value: animated.frame = frame_value
	elif sprite is Sprite2D:
		var still: Sprite2D = sprite as Sprite2D
		var texture: Texture2D = frames.get_frame_texture(key, frame_value)
		if texture != null and still.texture != texture: still.texture = texture
		still.flip_h = mirrored

func _apply_legacy_frames(sprite: Node2D, frames: SpriteFrames) -> void:
	# Existing uniform sheets need neither authored-name search nor weighted tracks.
	var key: String = "still"
	match profile.layout:
		"class5": key = "attack" if presenting_attack and not (player_controlled and attack_style == "bow") else CLASS_DIRECTIONS[facing4]
		"directional4": key = SHEET_DIRECTIONS[facing4]
		"directional8": key = "dir_" + str(facing8)
	if not frames.has_animation(key): return
	var count: int = frames.get_frame_count(key)
	if count <= 0: return
	var frame_value: int = 0
	if presenting_attack and profile.layout == "class5" and key == "attack":
		var marker: int = clampi(profile.attack_hit_frame, 0, count - 1)
		if visual_progress < attack_hit_ratio:
			frame_value = mini(maxi(0, marker - 1), int(visual_progress / attack_hit_ratio * marker))
		else:
			frame_value = marker + int((visual_progress - attack_hit_ratio) / (1.0 - attack_hit_ratio) * (count - marker))
	elif move_ratio > 0.01 and not presenting_attack: frame_value = posmod(int(gait), count)
	frame_value = clampi(frame_value, 0, count - 1)
	var mirrored: bool = direction.x < -0.1 if profile.layout == "still" else (key == "attack" and profile.layout == "class5" and facing4 == 2)
	if sprite is AnimatedSprite2D:
		var animated: AnimatedSprite2D = sprite as AnimatedSprite2D
		if animated.animation != key: animated.animation = key
		if animated.is_playing(): animated.pause()
		animated.flip_h = mirrored
		if animated.frame != frame_value: animated.frame = frame_value
	elif sprite is Sprite2D:
		var still: Sprite2D = sprite as Sprite2D
		var texture: Texture2D = frames.get_frame_texture(key, frame_value)
		if texture != null and still.texture != texture: still.texture = texture
		still.flip_h = mirrored
