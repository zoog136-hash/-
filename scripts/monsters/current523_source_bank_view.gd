extends "res://scripts/monsters/base508_monster_view.gd"
## The existing NPC clock delegates pixels and source layers to the shared preview.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const PRESENTATION = preload("res://scripts/animation/source_presentation_policy.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PICTURES_AHEAD = preload("res://scripts/monsters/boss_pictures_ahead.gd")
## Set by the population around a boss spawn: its next actions are prepared
## (_process below).
static var boss_spawn: bool = false
## ... and, where it can try again, a body whose first picture is not parsed yet
## is refused (ROLE_DEFERRED) with that work in `first_picture`, instead of
## parsing it in this frame.
static var first_picture_ahead: bool = false
static var first_picture: PICTURES_AHEAD = null
var selection_status: Dictionary = {}
var _preview: PREVIEW = null
## The body declares no idle action: its idle role is the walk, held on the
## walk's first frame (current523_source_bank_selection.core_roles_for).
var _idle_from_walk: bool = false
## Core roles the selection left out because the bank declares no action for
## them (attack, death; hit keeps its own track check below).
var _absent_roles: Dictionary = {}
## Stored direction of a body drawn in one direction only (-1: every facing).
var _fixed_direction: int = -1

static func source_only_request(record: Dictionary) -> bool:
	return SELECTION.source_only_request(record)

func configure_admitted(record: Dictionary, admission: Dictionary) -> bool:
	var started: int = HITCH.now()
	selection_status = SELECTION.select(record,admission)
	HITCH.detail("view.selection",started)
	if not selection_status.get("ok",false): return false
	var selected: Dictionary = selection_status
	if selected.get("runtime_actor_registry_required",false):
		var active_identity: Variant = selected.get("current523_npc_source_identity")
		if selected.get("definition_selection_only",false) or not active_identity is Dictionary or active_identity.is_empty():
			selection_status["ok"] = false
			selection_status["status"] = "source_only_pending"
			selection_status["reason"] = "current523_active_actor_registry_required_for_view"
			selection_status["selection_phase"] = "awaiting_active_actor_registry"
			return false
	# Keep these strong references through the first actual pose application,
	# even if publication of its later pages evicted an earlier cache entry.
	var prepared: Dictionary = prepare_first_cooked_pose(selected)
	if prepared.get("status") == "pending":
		selection_status = selected.duplicate(true)
		selection_status["ok"] = false
		selection_status["status"] = "selection_pending"
		selection_status["reason"] = PREVIEW.REFERENCE_BANK.ROLE_DEFERRED
		return false
	var candidate := PREVIEW.new()
	# Cached frame plans / composited layer groups (original_source_preview.gd).
	candidate.cached_frames = true
	started = HITCH.now()
	var configured: bool = candidate._configure_selected_roles(selected,"idle")
	HITCH.detail("view.roles",started)
	if not configured:
		selection_status = selected.duplicate(true)
		selection_status["ok"] = false
		selection_status["status"] = "source_only_pending" if selected.get("source_only",false) else "selection_pending"
		selection_status["reason"] = candidate.reference_bank_status.get("error","current523_npc_core_source_action_unavailable")
		candidate.free()
		return false
	if first_picture_ahead and first_picture_waits(candidate):
		selection_status = selected.duplicate(true)
		selection_status["ok"] = false
		selection_status["status"] = "selection_pending"
		selection_status["reason"] = PREVIEW.REFERENCE_BANK.ROLE_DEFERRED
		candidate.free()
		return false
	started = HITCH.now()
	_preview = candidate
	_preview._reference_request_context = selected.get("source_bank_context",{}).duplicate(true)
	_preview._reference_card_context = selected.duplicate(true)
	_preview.source_selection_status = selected.duplicate(true)
	_preview.reference_bank_status["purpose"] = "existing_npc_consumer"
	_preview.reference_bank_status["host_policy"] = selected.host_policy
	HITCH.detail("view.context",started)
	started = HITCH.now()
	_preview._load_reference_overlay_bindings(selected)
	HITCH.detail("view.overlay_bindings",started)
	started = HITCH.now()
	add_child(_preview)
	_tracks = _preview._playback_tracks
	_idle_from_walk = SELECTION.idle_from_walk(selected)
	_absent_roles = absent_roles(selected)
	_fixed_direction = single_body_direction(_tracks)
	_mode = _preview.source_playback_mode()
	_root = str(selected.manifest_path).get_base_dir()
	for role: String in selected.role_actions:
		var track: Dictionary = _tracks.get(role,{})
		timing_status[role] = {"effective_fps":track.get("effective_fps"),"origin":track.get("timing_origin"),"source_fps":track.get("fps")}
	attachment_status = _preview.attachment_status()
	_role = "idle"
	_clock = 0.0
	_sequence = -1
	_source_attack = false
	HITCH.detail("view.attach",started)
	started = HITCH.now()
	var initial_frame: bool = _preview.advance_reference_source(0.0,"idle",stored_direction(2))
	prepared.clear() # The applied sprites now own the complete initial pose.
	HITCH.detail("view.first_frame",started)
	if not initial_frame:
		selection_status["ok"] = false
		selection_status["status"] = "source_only_pending" if selected.get("source_only",false) else "selection_pending"
		selection_status["reason"] = _preview.reference_bank_status.get("error","current523_npc_initial_source_frame_unavailable")
		return false
	_roles_wanted = boss_spawn
	return true

## True when this body's first picture (idle, facing 2), or the first step a boss
## takes in its very next frame, is not parsed yet; the work, already started on
## worker tasks, is left in `first_picture`.
static func first_picture_waits(candidate: PREVIEW) -> bool:
	if candidate.cooked_actor(): return false
	var tracks: Dictionary = candidate._playback_tracks
	var fixed: int = single_body_direction(tracks)
	var direction: int = fixed if fixed >= 0 else posmod(2 + 3,8)
	var members: Array[String] = PICTURES_AHEAD.members_of(tracks.idle, direction, true)
	if tracks.has("walk"): members.append_array(PICTURES_AHEAD.members_of(tracks.walk, direction, true))
	var ahead := PICTURES_AHEAD.new(candidate._reference_bank, members)
	if ahead.step(): return false
	HITCH.count("view.first_picture_ahead")
	first_picture = ahead
	return true

## The field actor already interpolates its world position. Remove the
## translation in a looping walk only, using the preview's cached per-facing
## fit and the selected map's own step vectors. Shorter tracks use only
## the measured forward component, without forcing a player-sized stride.
func follow_field_motion(field: Variant) -> void:
	if not is_instance_valid(_preview): return
	var walk = preload("res://scripts/maps/source_walk_speed.gd")
	var coordinates: Variant = walk.coordinates_of(field)
	if coordinates == null or _preview.scale.x == 0 or _preview.scale.y == 0: return
	var steps: Array[Vector2] = []
	for step: Vector2 in walk.cell_steps(coordinates): steps.append(step / _preview.scale)
	_preview.root_motion_cell_steps = steps
	_preview.measure_field_stride = true
	_preview.cancel_walk_root_motion = true

## Core roles a selection does not bind (absent from its bank actions).
static func absent_roles(selected: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var bound: Variant = selected.get("role_actions", {})
	if not bound is Dictionary: return out
	for role: String in SELECTION.CORE_ACTIONS:
		if not (bound as Dictionary).has(role): out[role] = true
	return out

## The stored direction drawn for `facing` (the host facing + 3).
func stored_direction(facing: int) -> int:
	return _fixed_direction if _fixed_direction >= 0 else posmod(facing + 3,8)

## A body whose original idle declares its body layer in exactly one stored
## direction (every other direction is client_null "direction_absent"), such
## as 19446-19448 [페트라사막][보스 소환석] 봉인석 (group 0 only), is drawn in
## that direction whatever its facing: with the facing mapping alone it was
## drawn only while facing 5 and stood invisible otherwise. -1 for any body
## declared in more than one direction (unchanged) or tracks without frame
## layers (cooked actors).
static func single_body_direction(tracks: Dictionary) -> int:
	var track: Variant = tracks.get("idle")
	if not track is Dictionary or not (track as Dictionary).get("directions") is Array: return -1
	var directions: Array = track.directions
	if directions.size() != 8: return -1
	var found: int = -1
	for direction: int in range(8):
		var frames: Variant = directions[direction]
		if not frames is Array: return -1
		var drawn: bool = false
		for frame: Variant in frames:
			if not frame is Dictionary or not (frame as Dictionary).get("layers") is Array: return -1
			for layer: Variant in frame.layers:
				if layer is Dictionary and layer.get("kind") == "body" and not layer.has("client_null"):
					drawn = true
					break
			if drawn: break
		if not drawn: continue
		if found >= 0: return -1
		found = direction
	return found

## Only this gameplay NPC admission path opts in. Shared previews (player,
## UI cards, effects) never wait on the pilot queue or advance unseen frames.
static func prepare_first_cooked_pose(selected: Dictionary) -> Dictionary:
	var store = PREVIEW.COOKED_STORE
	if not store.npc_page_prewarm or selected.get("consumer") != "npc" or not store.available(): return {"status":"unsupported"}
	var cooked: Dictionary = store.lookup(selected)
	if cooked.is_empty() or not cooked.entry.runtime_tracks.has("idle"): return {"status":"unsupported"}
	# Matches configure_admitted's exact initial role/direction/time below.
	var state: int = store.initial_state(cooked.entry, "idle", 5)
	return store.prepare_state(cooked.actor, state) if state >= 0 else {"status":"unsupported"}

func duration(role: String) -> float:
	var track: Dictionary = _tracks.get(role,{})
	if track.is_empty() or bool(track.get("static_pending_timing",true)): return 0.0
	var directions: Array = track.get("directions",[])
	if directions.is_empty(): return 0.0
	# A cooked track has the same sum, added in the same order.
	var totals: Variant = track.get("direction_totals")
	if totals is PackedFloat64Array and totals.size() == directions.size(): return totals[0]
	var total: float = 0.0
	for frame: Dictionary in directions[0]: total += PRESENTATION.duration(frame)
	return total

## Set by a boss (monster.gd): its pages are read before they are shown, whatever
## their size.
var boss: bool = false

func advance(delta: float, state: String, facing: int, sequence: int, attacking: bool, dead: bool) -> void:
	if not is_instance_valid(_preview) or not _preview.installed(): return
	if sequence != _sequence and attacking and not dead and not _absent_roles.has("attack"):
		_sequence = sequence
		_source_attack = true
		_role = "attack"
		_clock = 0.0
		_preview.restart_reference_source("attack",sequence)
	var movement_role: String = "run" if state == "run" and _tracks.has("run") else ("walk" if state in ["walk","run","patrol","chase"] else "idle")
	# A sprite without a damaged action (no "hit" track) keeps its movement
	# pose; one without an attack action keeps it while attacking.
	var attack_shown: bool = (_source_attack or attacking) and not _absent_roles.has("attack")
	if _absent_roles.has("attack"): _source_attack = false
	# A body without a death action is not drawn once it has died.
	if dead and _absent_roles.has("death"):
		hide()
		return
	var role: String = "death" if dead else ("attack" if attack_shown else ("hit" if state == "hit" and _tracks.has("hit") else movement_role))
	if role != _role:
		_role = role
		_clock = 0.0
	_clock += maxf(delta,0.0)
	var step: float = maxf(delta,0.0)
	if _role == "idle" and _idle_from_walk:
		# The walk's first frame stands for the idle pose it does not have.
		_preview._clock = 0.0
		step = 0.0
	if not _preview.advance_reference_source(step,_role,stored_direction(facing)):
		selection_status["status"] = "source_only_pending" if selection_status.get("source_only",false) else "source_input_unavailable"
		selection_status["reason"] = _preview.reference_bank_status.get("error","current523_npc_source_frame_unavailable")
		hide()
		return
	_preview.look_ahead_cooked(stored_direction(facing), boss)
	last_source_frame = _preview.last_source_frame
	if _role == "attack":
		var total: float = duration(_role)
		if total <= 0.0 or _clock >= total: _source_attack = false

## The files of a boss's next actions (original bank only; cooked pages:
## look_ahead_cooked), parsed on worker tasks before the action is first shown:
## its first step and its attack, then how it is hit. They are let go once the
## attack has been shown, and stay within half of the store's idle budget, which
## is itself halved on low memory.
const ROLES_AHEAD_MAX_MSEC: int = 60000
var _roles_wanted: bool = false
var _roles_until: int = 0
var _roles_shown: bool = false
var _roles_pictures: PICTURES_AHEAD = null
func _process(_delta: float) -> void:
	# From the frame after its spawn on: a boss may strike in its first tick.
	if _roles_wanted: _roles_ahead()
	else: set_process(false)

func _roles_ahead() -> void:
	if _role == "attack": _roles_shown = true
	var bank: Variant = _preview._reference_bank if is_instance_valid(_preview) else null
	if bank == null or _preview.cooked_actor() or _role == "death" or not bank.LOADER.inputs_on() or _roles_pictures != null and Time.get_ticks_msec() >= _roles_until or _roles_shown and _role != "attack":
		_roles_pictures = null
		_roles_wanted = false
		return
	if _roles_pictures == null:
		var members: Array[String] = []
		for role: String in ["walk", "attack", "hit"]:
			if _tracks.has(role): members.append_array(PICTURES_AHEAD.members_of(_tracks[role], stored_direction(2), role != "attack"))
		_roles_until = Time.get_ticks_msec() + ROLES_AHEAD_MAX_MSEC
		_roles_pictures = PICTURES_AHEAD.new(bank, members, PICTURES_AHEAD.ASSETS.idle_budget("parsed") / 2)
	# Nothing can be added while every worker slot is taken.
	if not bank.LOADER.full(): _roles_pictures.step()

func source_frame_status() -> Dictionary:
	return _preview.reference_source_frame_status() if is_instance_valid(_preview) else {}

func displayed_body_bounds() -> Rect2:
	return _preview.displayed_body_bounds() if is_instance_valid(_preview) else Rect2()

func notify_current_source_spell_event(spell: Dictionary, stage: String, point: Vector2, facing: int, context: Dictionary = {}) -> bool:
	# The combat owner keeps admission, hit timing, target and effect budgets.
	# This admitted actor exposes only the shared original-pixel presentation API.
	if not bool(selection_status.get("ok",false)) or not is_instance_valid(_preview) or not _preview.installed(): return false
	return _preview.notify_current_source_spell_event(spell,stage,point,facing,context)

func source_effect_status() -> Dictionary:
	return _preview.source_effect_status.duplicate(true) if is_instance_valid(_preview) else {}
