extends Node2D
## Opt-in inspection of literal source pixels. This is NOT an approved compositor.
## No AnimationCatalog overrides, procedural transforms or gameplay hit clocks.
signal native_annotations(event: Dictionary)
signal native_effect_frame(event: Dictionary)
const WEAPON_BANKS=preload("res://scripts/animation/source_weapon_banks.gd")
var source_weapon_status:Dictionary={}
const POLICY = preload("res://scripts/animation/source_playback_policy.gd")
const PRESENTATION = preload("res://scripts/animation/source_presentation_policy.gd")
const SP2_COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const REFERENCE_EXCLUSIONS = preload("res://scripts/animation/source_reference_exclusions.gd")

# Observed Girtas copies are siblings for draw ordering, so explicitly follow
# their effect's inherited visibility rather than copying absent/hidden frames.
class ObservedGirtasCopy:
	extends BackBufferCopy
	var effect: Sprite2D
	func _enter_tree() -> void:
		if effect != null:
			effect.visibility_changed.connect(_sync_visibility)
		_sync_visibility()
	func _exit_tree() -> void:
		if is_instance_valid(effect) and effect.visibility_changed.is_connected(_sync_visibility):
			effect.visibility_changed.disconnect(_sync_visibility)
	func _sync_visibility() -> void:
		copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if is_instance_valid(effect) and effect.is_visible_in_tree() else BackBufferCopy.COPY_MODE_DISABLED

var reference_exclusion_status: Dictionary = {}
const INSTALL = preload("res://scripts/lineagem_pack_install.gd")
const REFERENCE_BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const PREPARED_LAYOUT = preload("res://scripts/resources/reference_sp2_prepared_bank.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const CURRENT523_BANK = preload("res://scripts/resources/current523_source_bank.gd")
const CURRENT523_EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
## Installed cooked actor pack (build-time composited frames, part SHA-256
## pinned at install). A preview whose exact selection/request was cooked
## plays its recorded frames instead of loading and verifying the SP2 bank.
const COOKED_STORE = preload("res://scripts/resources/cooked_actor_store.gd")
var _cooked: COOKED_STORE.CookedActor = null
var _cooked_entry: Dictionary = {}
var _cooked_sprites: Array[Sprite2D] = []
var _cooked_state: int = -1
var source_effect_status: Dictionary = {}
var _reference_bank: RefCounted
var _reference_card_context: Dictionary = {}
var _reference_request_context: Dictionary = {}
var _reference_overlay_parents: Dictionary = {}
var _reference_overlay_parent: Dictionary = {}
var _reference_attachment_parent: Dictionary = {}
var _reference_source_children: Dictionary = {}
var _reference_child_role: String = ""
var _reference_overlay_clock: float = -0.000000001
var _reference_overlay_key: String = ""
var _reference_frame_status: Dictionary = {}
## The frame status is read only by diagnostics/tests, so each frame keeps
## references to its inputs and reference_source_frame_status() builds the
## same dictionary on demand (it was deep-copied for every actor every frame).
var _reference_frame_inputs: Dictionary = {}
var _reference_texture_budget: Dictionary = {}
var _reference_texture_charges: Dictionary = {}
var _reference_child_problem: Dictionary = {}
## Offline cooking has no live card/NPC owner, but must capture its
## independently selected layers with the same pinned ancestry checks.
var _reference_capture_lineage: Dictionary = {}
var reference_bank_status: Dictionary = {}
var playback_mode_override: String = ""
## The same effect is shown again and again (floor drop effects): use one
## validated read-only bank for all of its views, as NPC bodies do.
var share_effect_bank: bool = false
var source_selection_status: Dictionary = {}
var _current523_source_only: bool = false
var _playback_tracks: Dictionary = {}
var _prepared_direction_totals: Dictionary = {}
var _playback_mode: String = "strict"
var _manifest_path: String = ""
var _manifest_records: Dictionary = {}
var _annotation_clock: float = -0.000000001
var _annotation_track_key: String = ""
var _overlay_nodes: Array[Node2D] = []
const COMBAT_FEEDBACK_CONSUMERS: Array = ["damage_effect","weapon_critical","combat_result"]
var _is_overlay: bool = false
var _overlay_facing: int = 0
var _caption_anchor: Vector2 = Vector2.INF
## Critical effects (weapon critical and the shared Critical). They draw above
## monster bodies, skill and spell effects (reference_vfx523 4, SkillVFX 12 is
## the HUD-like number layer above them: CombatVFX numbers stay on top at 12).
## At z 2 a boss body or a boss/skill effect drawn at the same spot covered
## the 0.3-0.6 s critical on the phone while the game counted it as shown.
const CRITICAL_CONSUMERS: Array = ["weapon_critical","combat_result"]
const CRITICAL_Z: int = 11
## One rendered frame of a combat feedback one-shot advances its clock by at
## most this much (one 24 fps source tick). The phone's frames during combat
## often take 100-300 ms (hit resolution, HUD publish): a 0.33 s critical
## advanced by the real delta skipped most of its four authored frames and
## ended after one or two rendered frames, so it looked absent. Clamped, every
## authored frame is on screen for at least one rendered frame; on a 60 fps
## frame nothing changes.
const FEEDBACK_MAX_STEP: float = 1.0 / 24.0
## Rendered frames on which this critical overlay had a visible drawable
## layer (read by the world's critical check when the overlay ends).
var feedback_drawn_frames: int = 0
## Source frames this critical overlay showed (diagnostics and tests).
var feedback_shown_frames: Dictionary = {}
## Rendered frames on which its drawable layer lay outside the camera (a
## critical on a monster off screen): not drawn, and not a missing effect.
var feedback_offscreen_frames: int = 0
var _effect_nodes: Dictionary = {}
var _last_token: String = ""
var _record: Dictionary = {}
var _root: String = ""
const GPU_ACTOR_TEXTURE = preload("res://scripts/resources/gpu_actor_texture.gd")
const SHARED_ASSETS = preload("res://scripts/resources/reference_sp2_asset_service.gd")
var _textures: Dictionary = {}
# Reference frames come from the process-wide asset store: local texture_key
# -> shared rendered key leased by this preview. Clocks/selection stay here.
var _texture_leases: Dictionary = {}
var _asset_owner: int = SHARED_ASSETS.new_owner()
var _layers: Array[Sprite2D] = []
var _source_body_style: Dictionary = {}
var _source_body_material: Material
var _role: String = "idle"
var source_facing: int = 0
var _clock: float = 0.0
var _sequence: int = -1
var _source_attack: bool = false
var _attack_completed: bool = false
var last_source_frame: int = -1

func current523_source_required(key: String) -> bool:
	if key == "class:current523": return true
	# Saved m508/m523 keys are stable identities, not permission to consume old
	# media. Final native card presentation requires the new original input.
	var consumer: String = key.get_slice(":",0)
	var identity: String = key.substr(key.find(":")+1)
	return CURRENT523_BANK.DECKS.has(consumer) and (identity.begins_with("m508:") or identity.begins_with("m523:"))

func current523_source_only_presentation() -> bool:
	# This is a final-input policy, not an assertion that the bank is installed.
	return _current523_source_only or bool(CURRENT523_BANK.options(_reference_request_context).get("enabled",false))

func configure(key: String, manifest_path: String, context: Dictionary = {}) -> bool:
	var source_only: bool = current523_source_required(key)
	_current523_source_only = source_only
	if source_only:
		clear()
	elif _configure_existing_source(key, manifest_path, context):
		# Keep an explicitly supplied source-bank configuration available to
		# later effect requests without replacing this working actor.
		_reference_request_context = context.duplicate(true)
		return true
	# A pending body must not discard the independent spell/item/invoke input.
	_reference_request_context = context.duplicate(true)
	var selected: Dictionary = CURRENT523_BANK.select_class(context) if key == "class:current523" else CURRENT523_BANK.select_card(key, context)
	if source_only:
		selected["source_only"] = true
		selected["legacy_media_fallback_allowed"] = false
		if not selected.get("ok",false): selected["status"] = "source_only_pending"
	if not bool(selected.get("enabled",false)):
		source_selection_status = selected
		return false
	if not selected.ok:
		source_selection_status = selected
		return false
	var shot: Dictionary = CURRENT523_BANK.ranged_selection(selected)
	if not shot.is_empty():
		var cooked := COOKED_STORE.available()
		if cooked and COOKED_STORE.has_entry(COOKED_STORE.selection_inputs(shot, playback_mode_override)):
			selected = shot
		elif not COOKED_STORE.phone_required and (not cooked or not COOKED_STORE.has_entry(COOKED_STORE.selection_inputs(selected, playback_mode_override))):
			if REFERENCE_BANK.declared_action(selected.manifest_path, selected.manifest_sha256, selected.sprite_id, shot.role_actions.attack) == 1:
				selected = shot
	var configured: bool = _configure_selected_roles(selected,"idle")
	# Role installation clears the preview, including its request context.
	# Restore the caller's context on both success and missing-body outcomes.
	_reference_request_context = context.duplicate(true)
	if not configured:
		source_selection_status = selected.duplicate(true)
		source_selection_status["status"] = "selection_pending"
		source_selection_status["reason"] = str(reference_bank_status.get("error","current523_source_action_unavailable"))
		if reference_bank_status.has("source_exclusion"):
			source_selection_status["source_exclusion"] = reference_bank_status.source_exclusion.duplicate(true)
		return false
	_reference_card_context = selected.duplicate(true)
	source_selection_status = selected.duplicate(true)
	source_weapon_status = {"requested_weapon_type":selected.source_weapon_type,"state":"current523_explicit_host_primary_source_actions","source_actions":selected.role_actions.duplicate(),"M_client_equivalence_verified":false}
	source_weapon_status["run_status"] = selected.get("run_status",{}).duplicate(true)
	reference_bank_status["purpose"] = "existing_card_consumer"
	reference_bank_status["request_key"] = key
	reference_bank_status["host_policy"] = selected.host_policy
	_load_reference_overlay_bindings(selected)
	return true

func current523_card_matches(key: String, context: Dictionary) -> bool:
	if _reference_bank == null or _reference_card_context.is_empty() or _reference_card_context.get("request_key","") != key or _reference_request_context != context:
		return false
	# The private config can receive a newly connected bank while the character
	# context stays the same. Rebind on the existing owner event when its pin or
	# location changes; do not keep the old bank merely because class/weapon match.
	var configured: Dictionary = CURRENT523_BANK.options(context)
	if not bool(configured.get("ok",false)): return false
	for field: String in ["manifest_path","manifest_sha256","overlay_whitelist_path","overlay_whitelist_sha256"]:
		var selected_value: Variant = _reference_card_context.get(field,"")
		if field.begins_with("overlay_") and _reference_card_context.get("source_bank_context") is Dictionary:
			selected_value = _reference_card_context.source_bank_context.get("current523_source_bank",{}).get(field,selected_value)
		if selected_value != configured.options.get(field,""): return false
	return true

func current523_role_available(role: String) -> bool:
	return _reference_bank != null and not _reference_card_context.is_empty() and installed() and _playback_tracks.has(role)

func source_bank_request_context() -> Dictionary:
	return _reference_request_context.duplicate(true)

func _configure_selected_roles(selected: Dictionary, initial_role: String) -> bool:
	# Selection/admission belongs to the existing card/NPC caller. Each optional
	# action is admitted independently, so missing HIT cannot remove valid RUN.
	COOKED_STORE.last_miss = ""
	var cooked: Dictionary = COOKED_STORE.lookup_inputs(COOKED_STORE.selection_inputs(selected,playback_mode_override)) if COOKED_STORE.available() else {}
	if cooked.is_empty() and COOKED_STORE.raw_fallback_refused():
		# Phone game pack: this sprite is cooked, so its original SP2 is not
		# installed; the missing entry is reported, never drawn from raw.
		reference_bank_status = {"ok":false,"error":"current523_cooked_entry_required","cooked_miss":COOKED_STORE.last_miss}
		return false
	if not cooked.is_empty() and _configure_cooked(cooked,str(selected.manifest_path),initial_role,str(selected.consumer),int(selected.sprite_id)):
		# The optional roles were resolved (and verified) by the cook run.
		var resolved: Dictionary = cooked.entry.get("resolved_selection",{})
		for field: String in ["role_actions","loop_policy","role_actor_ids","run_status","optional_role_status"]:
			if resolved.has(field): selected[field] = resolved[field].duplicate(true)
		reference_bank_status["run_status"] = selected.get("run_status",{}).duplicate(true)
		reference_bank_status["optional_role_status"] = selected.get("optional_role_status",{}).duplicate(true)
		return true
	var actions: Dictionary = selected.role_actions.duplicate()
	var loops: Dictionary = selected.loop_policy.duplicate()
	var role_actors: Dictionary = selected.get("role_actor_ids",{}).duplicate()
	var run_status: Dictionary = selected.get("run_status",{}).duplicate(true)
	var optional_status: Dictionary = {}
	for role: String in selected.get("optional_role_actions",{}):
		if actions.has(role): continue
		var loop: Variant = selected.get("optional_role_loop_policy",{}).get(role,true if role == "run" else null)
		var actor: Variant = selected.get("optional_role_actor_ids",{}).get(role)
		if not loop is bool or not REFERENCE_BANK.integer(actor,1):
			optional_status[role] = {"state":"optional_source_role_contract_missing"}
			continue
		var action: int = int(selected.optional_role_actions[role])
		var loaded: Dictionary = _optional_role_probe(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),role,action,loop,str(selected.consumer),int(actor))
		if loaded.get("error") == REFERENCE_BANK.ROLE_DEFERRED:
			# The caller retries later; never record the optional role as missing.
			# Background mode: prepare the combined bank's inputs meanwhile too.
			if REFERENCE_BANK.background_loading: REFERENCE_BANK.new().prefetch(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),actions,role_actors)
			reference_bank_status = {"ok":false,"error":REFERENCE_BANK.ROLE_DEFERRED}
			return false
		if not loaded.ok:
			optional_status[role] = {"state":"optional_source_action_unavailable","bank_problem":loaded.get("error","")}
			continue
		actions[role] = action
		loops[role] = loop
		role_actors[role] = int(actor)
		optional_status[role] = {"state":"selected_source_declared_optional_action","action_id":action,"source_actor_id":int(actor)}
	var configured: bool = _configure_reference_bank(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),actions,loops,initial_role,str(selected.consumer),role_actors)
	if not configured and reference_bank_status.get("error") == REFERENCE_BANK.ROLE_DEFERRED: return false
	if not configured and not optional_status.is_empty():
		var problem: String = str(reference_bank_status.get("error","optional_source_actions_unavailable"))
		for role: String in optional_status:
			optional_status[role] = {"state":"optional_source_action_unavailable","bank_problem":problem}
		actions = selected.role_actions.duplicate()
		loops = selected.loop_policy.duplicate()
		role_actors = selected.get("role_actor_ids",{}).duplicate()
		configured = _configure_reference_bank(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),actions,loops,initial_role,str(selected.consumer),role_actors)
	if selected.get("optional_role_actions",{}).has("run"):
		run_status["state"] = "selected_source_declared_run" if configured and actions.has("run") else "source_declared_run_unavailable_existing_walk"
		if optional_status.get("run",{}).has("bank_problem"): run_status["bank_problem"] = optional_status.run.bank_problem
	selected["role_actions"] = actions
	selected["loop_policy"] = loops
	selected["role_actor_ids"] = role_actors
	selected["run_status"] = run_status
	selected["optional_role_status"] = optional_status
	reference_bank_status["run_status"] = run_status.duplicate(true)
	reference_bank_status["optional_role_status"] = optional_status.duplicate(true)
	return configured

## Optional RUN/HIT admission: a full independent load_bank of that one action.
## It ran on every spawn, also for kinds whose combined bank was already
## prepared (a second uncached bank load per monster). The verdict depends only
## on these pinned inputs, so keep {ok, error} per request while the manifest
## stays pinned. The combined load that follows still verifies every member;
## if it fails the existing fallback drops the optional roles as before.
const OPTIONAL_PROBE_MEMO_MAX: int = 512
static var _optional_probe_memo: Dictionary = {}

static func _optional_role_probe(manifest_path: String, manifest_sha: String, sprite_id: int, role: String, action: int, loop: bool, consumer: String, actor: int) -> Dictionary:
	var key: String = var_to_str([manifest_path,manifest_sha,sprite_id,role,action,loop,consumer,actor])
	if _optional_probe_memo.has(key) and REFERENCE_BANK.MANIFEST_INDEX.pinned(manifest_path,manifest_sha):
		var known: Dictionary = _optional_probe_memo[key]
		# Most recently used last; the oldest is evicted first.
		_optional_probe_memo.erase(key)
		_optional_probe_memo[key] = known
		FRAME_HITCH.count("view.optional_probe_hit")
		return known
	var probe := REFERENCE_BANK.new()
	var loaded: Dictionary = probe.load_bank(manifest_path,manifest_sha,sprite_id,{role:action},{role:loop},consumer,{role:actor})
	var verdict: Dictionary = {"ok":bool(loaded.get("ok",false)),"error":str(loaded.get("error",""))}
	if verdict.error == REFERENCE_BANK.ROLE_DEFERRED: return verdict
	_optional_probe_memo.erase(key)
	while _optional_probe_memo.size() >= OPTIONAL_PROBE_MEMO_MAX: _optional_probe_memo.erase(_optional_probe_memo.keys()[0])
	_optional_probe_memo[key] = verdict
	FRAME_HITCH.count("view.optional_probe_miss")
	return verdict

func _configure_existing_source(key: String, manifest_path: String, context: Dictionary = {}) -> bool:
	var source_request_key: String = key
	var consumer_kind: String = key.get_slice(":", 0)
	clear()
	if manifest_path.is_empty() or not FileAccess.file_exists(manifest_path): return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not INSTALL.card_manifest_problem(parsed).is_empty(): return false
	var records: Dictionary = parsed.get("records", {})
	_manifest_records = records
	var selection: Dictionary = preload("res://scripts/lineagem_base508.gd").select_visual_key(key, context)
	if not selection.is_empty():
		source_selection_status = selection
		if selection.status != "selected": return false
		key = "sprite:" + str(int(selection.sprite_id))
	if not records.has(key):
		var binding: Dictionary = parsed.get("card_bindings", {}).get(key, {})
		var sprites: Array = binding.get("sprite_ids", [])
		if sprites.size() != 1: return false
		key = "sprite:" + str(int(sprites[0]))
	if not records.has(key): return false
	var candidate: Dictionary = records[key]
	if candidate.has("manifest"):
		var actor_path: String = str(candidate.manifest)
		if actor_path.is_absolute_path() or ".." in actor_path.split("/"): return false
		var actor: Variant = JSON.parse_string(FileAccess.get_file_as_string(INSTALL.resolve_file(manifest_path.get_base_dir(), actor_path)))
		if not actor is Dictionary: return false
		candidate = actor
	var tracks: Dictionary
	_root = manifest_path.get_base_dir()
	_playback_mode = POLICY.mode(_root, playback_mode_override)
	var weapon_selection:Dictionary=WEAPON_BANKS.select(candidate,_root,context,consumer_kind)
	candidate=weapon_selection.record
	source_weapon_status=weapon_selection.status
	tracks = POLICY.tracks(candidate, consumer_kind, _playback_mode)
	reference_exclusion_status = REFERENCE_EXCLUSIONS.apply(candidate, tracks, source_request_key, parsed)
	if not tracks.has("idle"): return false
	var layer_count: int = 0
	for role: String in ["idle", "walk", "run", "attack"]:
		if not tracks.has(role): continue
		var track: Dictionary = tracks[role]
		var directions: Array = track.get("directions", [])
		if directions.size() != 8:
			clear()
			return false
		for frames: Array in directions:
			if frames.is_empty():
				clear()
				return false
			for frame: Dictionary in frames:
				if not bool(track.get("static_pending_timing", false)) and float(frame.get("duration", 0.0)) < 0.0:
					clear()
					return false
				var frame_layers: Array = frame.get("layers", [])
				if frame_layers.is_empty():
					clear()
					return false
				layer_count = maxi(layer_count, frame_layers.size())
				for layer: Dictionary in frame_layers:
					var path: String = str(layer.get("path", ""))
					if path.is_absolute_path() or ".." in path.split("/"):
						clear()
						return false
					if not _textures.has(path):
						var image: Image = Image.load_from_file(INSTALL.resolve_file(_root, path))
						if image == null or image.is_empty():
							clear()
							return false
						_textures[path] = GPU_ACTOR_TEXTURE.from_image(image)
	return _configure_source_nodes(candidate, tracks, layer_count, manifest_path)

func configure_reference_bank(manifest_path: String, expected_manifest_sha: String, source_actor_id: int, explicit_role_action_bindings: Dictionary, caller_loop_policy: Dictionary, initial_role: String) -> bool:
	return _configure_reference_bank(manifest_path,expected_manifest_sha,source_actor_id,explicit_role_action_bindings,caller_loop_policy,initial_role,"")

func _configure_reference_bank(manifest_path: String, expected_manifest_sha: String, source_actor_id: int, explicit_role_action_bindings: Dictionary, caller_loop_policy: Dictionary, initial_role: String, card_consumer: String, role_actor_ids: Dictionary = {}) -> bool:
	return _configure_reference_bank_internal(manifest_path,expected_manifest_sha,source_actor_id,explicit_role_action_bindings,caller_loop_policy,initial_role,card_consumer,role_actor_ids,false)

## What an overlay asks the cooked store for. The playback mode in it looks for a
## settings file beside the bank each time (about a third of configuring a
## picture), so an overlay's answer is kept until the archive is opened anew.
static var _asked: Dictionary = {} # inputs -> answer
func _asked_inputs(manifest_path: String, manifest_sha: String, sprite: int, bindings: Dictionary, loops: Dictionary, consumer: String, role_actor_ids: Dictionary) -> Dictionary:
	if consumer != "overlay": return COOKED_STORE.request_inputs(manifest_path,manifest_sha,sprite,bindings,loops,consumer,role_actor_ids,playback_mode_override)
	var key: Array = [manifest_path,manifest_sha,sprite,bindings,loops,role_actor_ids,playback_mode_override,SP2_COMPOSITOR.screen_copy_available,CURRENT523_EFFECT.SOURCE.DEF.cache_generation()]
	var known: Variant = _asked.get(key)
	if known is Dictionary: return known
	if _asked.size() >= CURRENT523_EFFECT.KEPT_MOST: _asked.clear()
	var answer: Dictionary = COOKED_STORE.request_inputs(manifest_path,manifest_sha,sprite,bindings,loops,consumer,role_actor_ids,playback_mode_override)
	_asked[key.duplicate(true)] = answer
	return answer

## Keep the established override signature. Only the prepared item effect
## asks for a cooked overlay without admitting the raw bank fallback.
func _configure_reference_bank_internal(manifest_path: String, expected_manifest_sha: String, source_actor_id: int, explicit_role_action_bindings: Dictionary, caller_loop_policy: Dictionary, initial_role: String, card_consumer: String, role_actor_ids: Dictionary, require_cooked: bool) -> bool:
	var phase_started: int = FRAME_HITCH.now()
	clear()
	FRAME_HITCH.detail("view.clear",phase_started)
	_current523_source_only = not card_consumer.is_empty()
	if not explicit_role_action_bindings.has(initial_role):
		reference_bank_status = {"ok":false,"error":"Explicit initial caller role is required."}
		return false
	COOKED_STORE.last_miss = ""
	if COOKED_STORE.available() and COOKED_STORE.cookable_consumer(card_consumer):
		var asked: Dictionary = _asked_inputs(manifest_path,expected_manifest_sha,source_actor_id,explicit_role_action_bindings,caller_loop_policy,card_consumer,role_actor_ids)
		var cooked: Dictionary = COOKED_STORE.lookup_inputs(asked,card_consumer != "overlay")
		var looped_roles: Array = []
		var once_roles: Array = []
		if cooked.is_empty() and card_consumer == "overlay":
			# A moving flight (spell EffectSpriteID, arrow) asks its overlay to
			# loop; the cooked pack holds the same original frames once
			# (loop false), the only field the loop policy sets on a track.
			# Without this every flight on the phone rebuilt its frames from
			# the raw bank SP2 on the main thread.
			var once: Dictionary = {}
			for role: Variant in caller_loop_policy:
				once[role] = false
				if caller_loop_policy[role] == true: looped_roles.append(role)
			if not looped_roles.is_empty(): cooked = COOKED_STORE.lookup_inputs(COOKED_STORE.request_inputs(manifest_path,expected_manifest_sha,source_actor_id,explicit_role_action_bindings,once,card_consumer,role_actor_ids,playback_mode_override),false)
			else:
				# The other way round: 13 sprites (arrows 66 / 2349, stings, 래피드
				# 샷 23131) are cooked only as a repeating flight. The same frames
				# play once when the caller asks for once.
				var repeated: Dictionary = {}
				for role: Variant in caller_loop_policy: repeated[role] = true
				var inputs: Dictionary = COOKED_STORE.request_inputs(manifest_path,expected_manifest_sha,source_actor_id,explicit_role_action_bindings,repeated,card_consumer,role_actor_ids,playback_mode_override)
				if COOKED_STORE.has_entry(inputs):
					cooked = COOKED_STORE.lookup_inputs(inputs)
					once_roles = repeated.keys()
			if cooked.is_empty(): COOKED_STORE.report_miss(asked)
		if not cooked.is_empty() and _configure_cooked(cooked,manifest_path,initial_role,card_consumer,source_actor_id):
			for role: Variant in looped_roles:
				if not _playback_tracks.has(role) or not _playback_tracks[role] is Dictionary: continue
				var track: Dictionary = (_playback_tracks[role] as Dictionary).duplicate()
				track["loop"] = true
				_playback_tracks[role] = track
			for role: Variant in once_roles:
				if not _playback_tracks.has(role) or not _playback_tracks[role] is Dictionary: continue
				var track: Dictionary = (_playback_tracks[role] as Dictionary).duplicate()
				track["loop"] = false
				_playback_tracks[role] = track
			if not looped_roles.is_empty(): reference_bank_status["cooked_loop_policy"] = "caller_loop_on_cooked_once_frames"
			if not once_roles.is_empty(): reference_bank_status["cooked_loop_policy"] = "caller_once_on_cooked_loop_frames"
			return true
	if require_cooked:
		reference_bank_status={"ok":false,"error":"current523_item_effect_cooked_overlay_missing"}
		return false
	if COOKED_STORE.raw_fallback_refused():
		# Phone game pack: see _configure_selected_roles.
		reference_bank_status = {"ok":false,"error":"current523_cooked_entry_required","cooked_miss":COOKED_STORE.last_miss}
		return false
	var bank := REFERENCE_BANK.new()
	var shared_npc: bool = card_consumer == "npc"
	var shared_effect: bool = share_effect_bank and card_consumer == "overlay"
	var loaded: Dictionary = bank.load_shared_bank(manifest_path, expected_manifest_sha, source_actor_id, explicit_role_action_bindings, caller_loop_policy,card_consumer,role_actor_ids) if shared_npc or shared_effect else bank.load_bank(manifest_path, expected_manifest_sha, source_actor_id, explicit_role_action_bindings, caller_loop_policy,card_consumer,role_actor_ids)
	reference_bank_status = {"ok":loaded.ok,"error":loaded.get("error", ""),"purpose":"diagnostic_reference_preview","source_actor_id":source_actor_id,"manifest_sha256":expected_manifest_sha}
	reference_bank_status["source_dummy_exclusion_policy"] = loaded.get("source_dummy_exclusion_policy")
	reference_bank_status["map_consumer_contract_dependency"] = loaded.get("map_consumer_contract_dependency")
	if loaded.has("source_exclusion"):
		reference_bank_status["source_exclusion"] = loaded.source_exclusion.duplicate(true)
		reference_bank_status["excluded_source_actor_id"] = loaded.excluded_source_actor_id
	if not loaded.ok: return false
	_reference_bank = bank
	_root = manifest_path.get_base_dir()
	phase_started = FRAME_HITCH.now()
	_playback_mode = POLICY.mode(_root,playback_mode_override) if not card_consumer.is_empty() else (playback_mode_override if playback_mode_override in ["strict", "compatible"] else "strict")
	# Source FPS remains null when absent. Existing production policy owns only
	# the effective compatibility rate; strict mode holds unresolved actions.
	var tracks: Dictionary
	var layout: Dictionary = {}
	if shared_npc and bank._prepared_snapshot != null:
		# Timing policy changes durations/observations, never source layer topology.
		layout = bank._prepared_snapshot.layout()
		tracks = bank._prepared_snapshot.npc_timing_tracks(_playback_mode)
		_prepared_direction_totals = bank._prepared_snapshot.npc_timing_totals(_playback_mode, tracks)
	elif shared_npc or shared_effect:
		# Layers and provenance are the shared read-only record; tracks, frames,
		# clock and nodes stay this view's own.
		tracks = POLICY.tracks_from_prepared(loaded.record,card_consumer,_playback_mode)
	else:
		tracks = POLICY.tracks(loaded.record,card_consumer,_playback_mode) if not card_consumer.is_empty() else loaded.tracks
	FRAME_HITCH.detail("view.playback_tracks",phase_started)
	phase_started = FRAME_HITCH.now()
	var layer_count: int = 0
	if not layout.is_empty():
		layer_count = int(layout.layer_count)
	else:
		for track: Dictionary in tracks.values():
			for frames: Array in track.directions:
				for frame: Dictionary in frames: layer_count = maxi(layer_count, frame.layers.size())
	_configure_source_nodes(loaded.record, tracks, layer_count, manifest_path, layout)
	FRAME_HITCH.detail("view.source_nodes",phase_started)
	_role = initial_role
	return true

## Cooked mode: the recorded tracks replace the bank; _reference_bank holds a
## marker so every existing "configured" check and clock path stays the same.
class CookedBank:
	extends RefCounted
	var _manifest_sha: String = ""
	var _prepared_snapshot: RefCounted = null

## `cooked`: {actor, entry} from cooked_actor_store.gd lookup_inputs().
func _configure_cooked(cooked: Dictionary, manifest_path: String, initial_role: String, consumer: String, sprite_id: int) -> bool:
	var entry: Dictionary = cooked.entry
	if not entry.runtime_tracks.has(initial_role): return false
	clear()
	var marker := CookedBank.new()
	marker._manifest_sha = str(entry.inputs.get("manifest_sha256",""))
	_reference_bank = marker
	_cooked = cooked.actor
	_cooked_entry = entry
	_cooked_state = -1
	_ahead_state = -1
	_current523_source_only = not consumer.is_empty()
	_root = manifest_path.get_base_dir()
	_manifest_path = manifest_path
	_playback_mode = str(entry.get("mode","strict"))
	_playback_tracks = entry.runtime_tracks.duplicate()
	_record = {"source_sprite_id":sprite_id,"cooked_actor":_cooked.key}
	_role = initial_role
	reference_bank_status = {"ok":true,"error":"","purpose":"cooked_actor","source_actor_id":sprite_id,"manifest_sha256":marker._manifest_sha,"cooked_actor":_cooked.key,"cooked_format":COOKED_STORE.FORMAT.FORMAT}
	visible = true
	return true

func cooked_actor() -> bool:
	return _cooked != null

## The local player's body only (player.gd): read this cooked entry's pages on
## worker threads ahead of use and keep them out of reserve eviction
## (cooked_actor_store.gd warm_entry). Call once per rendered frame.
var _cooked_warm: bool = false
func keep_cooked_warm() -> void:
	if _cooked == null:
		release_cooked_warm()
		return
	_cooked_warm = true
	COOKED_STORE.warm_entry(_cooked, _cooked_entry)

## A boss or a large monster body (current523_source_bank_view.gd): once per
## drawn state, asks for the pages it needs next (cooked_actor_store.gd look_ahead).
var _ahead_state: int = -1
var _ahead_direction: int = -1
func look_ahead_cooked(source_direction: int, boss: bool) -> void:
	if _cooked == null or (_cooked_state == _ahead_state and source_direction == _ahead_direction): return
	_ahead_state = _cooked_state
	_ahead_direction = source_direction
	if boss or COOKED_STORE.large_body(_cooked): COOKED_STORE.look_ahead(_cooked, _cooked_entry, _role, source_direction, _cooked_state)

func release_cooked_warm() -> void:
	if not _cooked_warm: return
	_cooked_warm = false
	COOKED_STORE.release_warm_pages()

func advance_reference_source(delta: float, explicit_role: String, stored_direction: int) -> bool:
	if _reference_bank == null or not _playback_tracks.has(explicit_role) or stored_direction < 0 or stored_direction > 7 or not is_finite(delta) or delta < 0.0: return false
	if explicit_role != _role:
		_role = explicit_role
		_clock = 0.0
	source_facing = stored_direction
	_advance_selected_source(delta, stored_direction)
	return _reference_bank != null

func restart_reference_source(explicit_role: String, sequence: int) -> bool:
	if _reference_bank == null or not _playback_tracks.has(explicit_role): return false
	_role = explicit_role
	_sequence = sequence
	_clock = 0.0
	_source_attack = false
	_attack_completed = false
	_annotation_clock = -0.000000001
	_annotation_track_key = ""
	_reference_overlay_clock = -0.000000001
	_reference_overlay_key = ""
	for child: Node2D in _reference_source_children.values():
		if is_instance_valid(child): child.free()
	_reference_source_children.clear()
	_reference_child_role = ""
	_last_token = ""
	return true

func reference_source_frame_status() -> Dictionary:
	if _cooked != null:
		var track: Dictionary = _playback_tracks.get(_role,{})
		return {"purpose":"cooked_actor","request_key":str(_reference_card_context.get("request_key","")),"role":_role,"source_action_id":track.get("source_action_id"),"source_actor_id":track.get("source_sprite_id"),"stored_direction":source_facing,"source_frame":last_source_frame,"cooked_actor":_cooked.key,"cooked_state":_cooked_state,"actual_observed_original_bytes":null,"M_visual_equivalence_verified":false}
	if not _reference_frame_inputs.is_empty():
		_reference_frame_status = _build_reference_frame_status(_reference_frame_inputs)
		_reference_frame_inputs = {}
	return _reference_frame_status.duplicate(true)

func _build_reference_frame_status(inputs: Dictionary) -> Dictionary:
	var shown: Array = []
	for layer: Dictionary in inputs.layers: shown.append(_shown_source_provenance(layer, inputs.attachment))
	var track: Dictionary = inputs.track
	var card: Dictionary = inputs.card
	var overlay: Dictionary = inputs.overlay
	var attachment: Dictionary = inputs.attachment
	return {"purpose":inputs.purpose,"consumer":inputs.consumer,"request_key":card.get("request_key",overlay.get("request_key",attachment.get("request_key",""))),"overlay_parent":overlay.duplicate(true),"attachment_parent":attachment.duplicate(true),"role":inputs.role,"source_action_id":track.source_action_id,"source_action_key":track.source_action_key,"source_actor_id":track.get("source_sprite_id",inputs.record_sprite_id),"source_body_id":track.get("source_body_id"),"selected_identity_actor_id":inputs.record_sprite_id,"stored_direction":inputs.direction,"selected_layers":shown,"actual_observed_original_bytes":null,"whole_file_use":false,"actual_main_game_feature_use":bool(inputs.in_main) and not shown.is_empty(),"M_visual_equivalence_verified":false}

static func _effect_node_key(layer: Dictionary) -> Variant:
	# The bank assigns ordered identities for verified native bindings and
	# for legacy compact clothes with independently proven literal paths.
	return PREPARED_LAYOUT.effect_node_key(layer)

func _configure_source_effect_node(effect: Dictionary, candidate: Dictionary) -> void:
	var id: int = int(effect.layer_id)
	var node_key: Variant = _effect_node_key(effect)
	if _effect_nodes.has(node_key): return
	var effect_node: Sprite2D = Sprite2D.new()
	effect_node.name = "SourceAttachment" + str(id)
	if node_key is String:
		effect_node.name += "_Instance" + str(_effect_nodes.size())
		effect_node.set_meta("source_layer_instance_key",effect.source_layer_instance_key)
	effect_node.centered = false
	effect_node.offset = cell_origin
	effect_node.z_index = 1
	var style: Dictionary = POLICY.effect(effect.get("source_attributes", []), _playback_mode)
	if bool(effect.get("source_attributes_unresolved", false)): style = {"enabled":false,"reason":"source_attribute_inheritance_unverified"}
	# Identity-scoped observation candidate; never generalizes attr8/128.
	var observed_girtas: bool = SP2_COMPOSITOR.screen_copy_available and _playback_mode == "compatible" and int(candidate.get("body_id", 0)) == 22258 and id in [22260, 22261] and not "--lineagem-girtas-legacy-blend" in OS.get_cmdline_user_args()
	if observed_girtas:
		style = {"enabled":true,"alpha":1.0,"origin":"Girtas_only_five_M_GIF_pose_observations_exact_equation_unverified"}

	effect_node.set_meta("compatibility_style", style)
	if observed_girtas:
		var copy: ObservedGirtasCopy = ObservedGirtasCopy.new()
		effect_node.hide()
		copy.effect = effect_node
		copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
		copy.z_index = 1 if id == 22261 else 2
		add_child(copy)
		effect_node.z_index = copy.z_index
		effect_node.set_meta("observed_backbuffer", copy)
		var shader_material: ShaderMaterial = ShaderMaterial.new()
		shader_material.shader = preload("res://shaders/source_girtas_observed_blend.gdshader")
		shader_material.set_shader_parameter("screen_operation", id == 22260)
		effect_node.material = shader_material
	elif bool(style.get("enabled", false)):
		# One material per attachment node (view-owned, as before); multiply is
		# the alpha-aware multiply material.
		if int(style.blend_mode) == CanvasItemMaterial.BLEND_MODE_MUL:
			effect_node.material = SP2_COMPOSITOR.new_multiply_material()
		else:
			var material: CanvasItemMaterial = CanvasItemMaterial.new()
			material.blend_mode = int(style.blend_mode)
			effect_node.material = material
		effect_node.modulate.a = float(style.alpha)
	effect_node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect_node.set_meta("source_layer_id", id)
	effect_node.set_meta("source_attributes", effect.get("source_attributes", []))
	effect_node.set_meta("blend_status", effect.get("blend_status", "unverified"))
	effect_node.hide()
	add_child(effect_node)
	_effect_nodes[node_key] = effect_node

func _configure_source_nodes(candidate: Dictionary, tracks: Dictionary, layer_count: int, manifest_path: String, layout: Dictionary = {}) -> bool:
	# Exact attachment nodes stay linked even while their source blend is unresolved.
	if not layout.is_empty():
		for effect: Dictionary in layout.effects: _configure_source_effect_node(effect,candidate)
	else:
		# Preserve the mutable/nonprepared traversal and first-occurrence behavior.
		for track: Dictionary in tracks.values():
			for frames: Array in track.directions:
				for frame: Dictionary in frames:
					for effect: Dictionary in frame.get("effect_layers", []): _configure_source_effect_node(effect,candidate)
	_record = candidate
	var root_attributes: Array = candidate.get("source_attributes", []).duplicate()
	if root_attributes.is_empty():
		for directive: Dictionary in candidate.get("source_all_declarations", {}).get("directives", []):
			if int(directive.get("code", -1)) == 104: root_attributes.append(str(directive.body))
	_source_body_style = POLICY.effect(root_attributes, _playback_mode) if not root_attributes.is_empty() else {}
	_source_body_material = null
	if bool(_source_body_style.get("enabled", false)):
		if int(_source_body_style.blend_mode) == CanvasItemMaterial.BLEND_MODE_MUL:
			_source_body_material = SP2_COMPOSITOR.new_multiply_material()
		else:
			var body_material := CanvasItemMaterial.new()
			body_material.blend_mode = int(_source_body_style.blend_mode)
			_source_body_material = body_material
	_playback_tracks = tracks
	_manifest_path = manifest_path
	_is_overlay = bool(candidate.get("one_shot_overlay", false))
	for index: int in range(layer_count):
		var sprite: Sprite2D = Sprite2D.new()
		sprite.centered = false
		sprite.offset = cell_origin
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		_layers.append(sprite)
		invalidate_applied_frame()
	visible = true
	return true

func _prune_source_overlays() -> void:
	# Completed one-shots remain as freed handles until their next owner call.
	# Compact the live nodes in their existing order.
	var kept: int = 0
	for index: int in _overlay_nodes.size():
		var overlay: Variant = _overlay_nodes[index]
		if not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): continue
		if kept != index: _overlay_nodes[kept] = overlay
		kept += 1
	if kept != _overlay_nodes.size(): _overlay_nodes.resize(kept)

func clear() -> void:
	release_cooked_warm()
	_reference_bank = null
	_forget_walk_fits()
	walk_root_motion_offset = Vector2.ZERO
	if cancel_walk_root_motion: position = Vector2.ZERO
	source_effect_status.clear()
	_reference_card_context.clear()
	_reference_request_context.clear()
	_reference_overlay_parents.clear()
	_reference_overlay_parent.clear()
	_reference_attachment_parent.clear()
	_reference_child_problem.clear()
	for child: Node2D in _reference_source_children.values():
		if is_instance_valid(child): child.free()
	_reference_source_children.clear()
	_reference_child_role = ""
	_reference_overlay_clock = -0.000000001
	_reference_overlay_key = ""
	reference_bank_status.clear()
	_reference_frame_status.clear()
	_reference_frame_inputs = {}
	reference_exclusion_status.clear()
	source_weapon_status.clear()
	_record = {}
	_source_body_style.clear()
	_source_body_material = null
	source_selection_status.clear()
	_playback_tracks.clear()
	_prepared_direction_totals = {}
	_manifest_records.clear()
	_annotation_clock = -0.000000001
	_annotation_track_key = ""
	_is_overlay = false
	# Combat feedback (hit, weapon critical, result) is a world-anchored
	# one-shot of an already resolved hit, not part of this actor's pose: a
	# re-selected body (weapon swap, class card or polymorph refresh) must not
	# cut it off mid-track. It frees itself when its own track ends, and
	# clear_current523_combat_feedback() still retires it with the combat.
	var kept_feedback: Array[Node2D] = []
	for overlay: Variant in _overlay_nodes:
		if not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): continue
		if overlay._reference_overlay_parent.get("consumer") in COMBAT_FEEDBACK_CONSUMERS and overlay.is_set_as_top_level():
			kept_feedback.append(overlay)
			continue
		overlay.free()
	_overlay_nodes = kept_feedback
	_release_reference_texture_charges()
	_reference_texture_budget = {}
	_last_token = ""
	for effect_node: Sprite2D in _effect_nodes.values():
		var copy: BackBufferCopy = effect_node.get_meta("observed_backbuffer") as BackBufferCopy if effect_node.has_meta("observed_backbuffer") else null
		if copy != null: copy.free()
		effect_node.free()
	_effect_nodes.clear()
	_release_shared_textures()
	_textures.clear()
	for sprite: Sprite2D in _layers:
		sprite.free()
	_layers.clear()
	for sprite: Variant in _composite_nodes.values():
		if is_instance_valid(sprite): sprite.free()
	_composite_nodes.clear()
	_frame_plans.clear()
	_cached_applied_plan = {}
	for sprite: Sprite2D in _cooked_sprites:
		if is_instance_valid(sprite): sprite.free()
	_cooked_sprites.clear()
	_cooked = null
	_cooked_entry = {}
	_cooked_state = -1
	invalidate_applied_frame()
	_role = "idle"
	_clock = 0.0
	_sequence = -1
	_source_attack = false
	_attack_completed = false
	last_source_frame = -1
	hide()

## Seconds one loop of `role` takes at its own source clock (first stored
## direction), 0 when the role is missing or untimed.
func role_cycle_seconds(role: String) -> float:
	var track: Variant=_playback_tracks.get(role)
	if not track is Dictionary or bool(track.get("static_pending_timing",false)): return 0.0
	var directions: Array=track.get("directions",[])
	if directions.is_empty() or not directions[0] is Array: return 0.0
	var totals: Variant=_prepared_direction_totals.get(role)
	if totals is PackedFloat64Array and not totals.is_empty():return totals[0]
	var total: float=0.0
	for item: Variant in directions[0]:
		if item is Dictionary:total+=PRESENTATION.duration(item)
	return total

## The shown action and its progress, for resume_source_pose() after this
## actor's body was set up again with another weapon or class. {} when empty.
func source_pose() -> Dictionary:
	if not installed(): return {}
	return {"role":_role,"clock":_clock,"cycle":role_cycle_seconds(_role),"sequence":_sequence,"source_attack":_source_attack,"attack_completed":_attack_completed}

## Goes on with `pose` in the body just configured: the same walk or idle phase,
## and an attack already begun plays on instead of starting over. Only this
## picture's clock is set; hit marker, speed and duration belong to actor_motion.gd.
func resume_source_pose(pose: Dictionary) -> void:
	if pose.is_empty() or not installed() or not _playback_tracks.has(pose.role): return
	_sequence = pose.sequence
	_source_attack = pose.source_attack
	_attack_completed = pose.attack_completed
	_role = pose.role
	_clock = pose.clock
	if bool(_playback_tracks[_role].loop):
		# One loop of the new body's own length, at the same part of it.
		var cycle: float = role_cycle_seconds(_role)
		_clock = fposmod(_clock, pose.cycle) / pose.cycle * cycle if pose.cycle > 0.0 and cycle > 0.0 else 0.0
	else:
		# What this action has already started (sounds, overlays) is not started twice.
		var key: String = _role + (":" + str(_sequence) if _role == "attack" else "")
		_annotation_track_key = key
		_annotation_clock = _clock
		_reference_overlay_key = key
		_reference_overlay_clock = _clock

## Length of one stored direction of `role` (cooked or raw-bank track), as
## _advance_selected_source plays it; 0 when missing or untimed.
func role_direction_seconds(role: String, direction: int) -> float:
	var track: Variant = _playback_tracks.get(role)
	if not track is Dictionary or bool(track.get("static_pending_timing",false)): return 0.0
	var directions: Array = track.get("directions",[])
	if direction < 0 or direction >= directions.size() or not directions[direction] is Array: return 0.0
	if _cooked != null:
		var cooked_totals: Variant = track.get("direction_totals")
		return float(cooked_totals[direction]) if cooked_totals != null and direction < cooked_totals.size() else 0.0
	var totals: Variant = _prepared_direction_totals.get(role)
	if totals is PackedFloat64Array and direction < totals.size(): return totals[direction]
	var total: float = 0.0
	for item: Variant in directions[direction]:
		if item is Dictionary: total += PRESENTATION.duration(item)
	return total

## --- Cell origin -----------------------------------------------------------
## An original frame's offsets start at the upper left corner of its cell's
## 48x24 box, as the original floor tiles do, not at the cell centre: standing
## bodies are centred at x 24.0 (classes), 24.5 (NPCs) and 24.5 (transforms) in
## all eight directions, and the floor item pictures at (24, 11) (cooked r11 and
## the original bank, 2026-12-22). This node stands on the cell centre (the foot point),
## so drawn unshifted every body stood (24, 12) px beside its own name, ring,
## touch point and blocked cells (user 2026-12-21: "이미지 위치와 실제위치가 달라").
## The offset is on the sprites, not on this node: nested effects are not
## shifted twice and every node position keeps its meaning.
const CELL_ORIGIN := Vector2(-24, -12)
## Vector2.ZERO for a host that lays the picture out itself (settings window).
var cell_origin: Vector2 = CELL_ORIGIN

## --- Walk root motion ------------------------------------------------------
## The original walk/run frames carry the step itself: across one cycle the
## body's frame offsets advance about one cell (523 elf 15282 walking up: body
## y +2, +1, 0, -4, -9, -11, -12, -17, then frame 0 again). The original client
## holds the actor on its step cell while those frames play. TWILIGHT moves the
## player node smoothly at the original 2.25 cells/s, so drawing the frames
## unchanged applied the step twice: the picture ran ahead by up to one cell and
## jumped back at every cycle (user report 2026-11-19, "앞뒤로 왔다갔다";
## phone recording: background smooth, character sawtooth with the cycle).
## A host that moves its actor smoothly turns this on; the preview then removes
## the frames' linear drift (least-squares slope of the body anchor over the
## frame index, measured from the same source frames or cooked states) so the
## pose changes stay and only the built-in travel is cancelled.
var cancel_walk_root_motion: bool = false
var walk_root_motion_offset: Vector2 = Vector2.ZERO
var _root_motion_fits: Dictionary = {}
## The fit of the cooked track and direction shown last (one track belongs to
## one role of one body).
var _fit_track: Dictionary = {}
var _fit_direction: int = -1
var _fit_value: Vector2 = Vector2.ZERO
func _forget_walk_fits() -> void:
	_root_motion_fits.clear()
	_fit_track = {}
	_fit_direction = -1
## Below this travel per cycle (source px) or fit quality the frames are an
## in-place walk and are drawn unchanged.
const ROOT_MOTION_MIN_TRAVEL: float = 6.0
## One-cell screen steps (this node's source px) of the field the host walks
## on, or empty. One original walk/run loop travels exactly one cell, so a fitted
## travel near one of them is replaced by that exact step: a single odd frame
## (523 elf 15282 walk, directions 0/2/6: frame 0's box sits ~20 px off the
## line) skewed the least-squares slope to 37 px per loop instead of 24 and
## left a sawtooth of that difference.
var root_motion_cell_steps: Array[Vector2] = []:
	set(value):
		if value == root_motion_cell_steps: return
		root_motion_cell_steps = value
		_forget_walk_fits()
## Followers (magic doll, relic) measure the step end to end instead: the 523
## relic 29540 floats up and down while it steps (S: body y -58, -63, -70, -71,
## -66, -57, -50, -42), so the least-squares line misses the fit quality and
## its step stayed in the frames (drawn back by about 14 px at every loop), and
## on the doll 9699 (N) the line left 2 px of jump back at the seam. The loop's
## own travel from frame 0 to its last frame (one frame short of the next loop)
## keeps the authored float and always continues forward across the seam.
var root_motion_endpoint_fit: bool = false
## A field monster can have a partial stride. No change to player/follower loops.
var measure_field_stride: bool = false
const ROOT_MOTION_MIN_R2: float = 0.6
## How far from one facing step (share of its length) a loop's travel may read
## and still be that step: the box of a moving body is not its exact foot.
const ROOT_MOTION_STEP_TOLERANCE: float = 0.35

## `index` is the loop position in frames, fractional inside a frame: the
## body's cell origin (host position minus the travel the loop has covered)
## stays put while a frame is shown, so the authored feet stay planted on the
## ground and the body steps with the authored frame offsets, as the client
## draws an actor at its cell plus the frame offset (user report 2026-11-20,
## "손발은 아직 살짝 어색": cancelling whole frames moved the planted foot
## with the body by the full walk speed, 3.6 px per frame at 30 fps).
func _apply_walk_root_motion(track: Dictionary, frames: Array, source_direction: int, index: float, static_track: bool) -> void:
	var correction: Vector2 = Vector2.ZERO
	if cancel_walk_root_motion and not static_track and _role in ["walk", "run"] and bool(track.get("loop", false)) and frames.size() >= 3:
		if _cooked == null or source_direction != _fit_direction or not is_same(track, _fit_track):
			var key: String = "%s:%d:%d:%s:%s:%s" % [_role, source_direction, frames.size(), str(track.get("source_sprite_id", "")), str(track.get("source_action_id", "")), _cooked.key if _cooked != null else "sp2"]
			if not _root_motion_fits.has(key): _root_motion_fits[key] = _fit_walk_root_motion(frames, source_direction)
			_fit_value = _root_motion_fits[key]
			_fit_track = track
			_fit_direction = source_direction
		correction = -_fit_value * index
	if correction != walk_root_motion_offset or (cancel_walk_root_motion and position != correction * scale):
		walk_root_motion_offset = correction
		# Offsets are in this node's (source pixel) space; position is the parent's.
		if cancel_walk_root_motion: position = correction * scale

## Per-frame body anchor of `frames` in source pixels, or [] when unknown.
func _walk_anchor_points(frames: Array, source_direction: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for k: int in frames.size():
		var frame: Dictionary = frames[k]
		if _cooked != null:
			var state: int = COOKED_STORE.state_for(_cooked_entry, _role, source_direction, int(frame.get("cooked_index", k)), 0.0, false)
			if state < 0 or state >= _cooked.index.states.size(): return []
			var items: PackedInt32Array = _cooked.index.states[state]
			var body: Rect2 = cooked_body_box(items, _cooked.index.images)
			if not body.has_area(): return []
			points.append(body.get_center())
			continue
		var found: bool = false
		for layer: Variant in frame.get("layers", []):
			if layer is Dictionary and layer.get("kind", "") == "body" and layer.get("offset") is Array and layer.offset.size() >= 2:
				points.append(Vector2(float(layer.offset[0]), float(layer.offset[1])))
				found = true
				break
		if not found: return []
	return points

## The box of a cooked state's body and shadow. Glow layers (ADD, or drawn over
## the body) are left out: a transform's aura that stands still or swings hid
## the body's one-cell travel inside the common box, so nothing was cancelled
## and the body ran one cell ahead and jumped back at every loop (user video
## 2026-12-22; 563 of 12752 walk/run directions of the cooked transforms).
static func cooked_body_box(items: PackedInt32Array, images: PackedInt32Array) -> Rect2:
	var boxes: Array[Rect2] = [Rect2(), Rect2(), Rect2()]
	for at: int in range(0, items.size(), COOKED_STORE.FORMAT.ITEM_STRIDE):
		var image: int = items[at] * 5
		var rect := Rect2(items[at + 1], items[at + 2], images[image + 3], images[image + 4])
		var solid: bool = items[at + 3] != CanvasItemMaterial.BLEND_MODE_ADD
		for kind: int in 3:
			if (kind == 0 and (not solid or items[at + 4] > 0)) or (kind == 1 and not solid): continue
			boxes[kind] = rect if not boxes[kind].has_area() else boxes[kind].merge(rect)
	for box: Rect2 in boxes:
		if box.has_area(): return box
	return Rect2()

## Linear drift per frame of the body anchor, or ZERO for an in-place cycle.
func _fit_walk_root_motion(frames: Array, source_direction: int) -> Vector2:
	var points: Array[Vector2] = _walk_anchor_points(frames, source_direction)
	if points.size() < 3: return Vector2.ZERO
	if root_motion_cell_steps.is_empty():
		return endpoint_root_motion(points) if root_motion_endpoint_fit else fit_root_motion(points)
	var facing: Vector2 = facing_cell_step(source_direction, root_motion_cell_steps)
	return loop_root_motion(points, facing, measure_field_stride)

## The one-cell step (of `steps`) this stored direction walks: the host faces
## source_direction - 3 (source_direction_for), eight 45° headings from E.
static func facing_cell_step(source_direction: int, steps: Array[Vector2]) -> Vector2:
	var heading: float = float(posmod(source_direction - 3, 8)) * PI / 4.0
	var best: Vector2 = Vector2.ZERO
	var best_difference: float = INF
	for step: Vector2 in steps:
		var difference: float = absf(angle_difference(step.angle(), heading))
		if difference < best_difference:
			best_difference = difference
			best = step
	return best

## Per-frame travel to cancel in one walk/run loop. The original draws the
## actor at its cell plus the frame offset and advances one cell per loop in
## the facing direction; the host here moves the actor by itself, so what the
## frames travel along that heading has to go or the body jumps back by it at
## the seam. Sideways sway is authored and stays. The travel is read twice:
## first to last frame (keeps a float, but one odd frame spoils it) and as the
## median over all frame pairs (ignores odd frames, but not a long sway). A
## loop that either reading puts within ROOT_MOTION_STEP_TOLERANCE of one step
## cancels exactly that step (a field monster, up to half a step off, at most
## its own stride). Any other reading is the box, not the walk: spread wings,
## a long weapon or a raised arm pull its middle by up to five steps, forward
## or backward, while the legs still travel one (cooked 523 transforms,
## 2026-12-22: median 0.92 over the 204 loops that read otherwise). So a loop
## that clearly travels cancels one step and never more; one that reads small
## or slightly backward is an in-place cycle.
static func loop_root_motion(points: Array[Vector2], step: Vector2, own_stride: bool = false) -> Vector2:
	var n: int = points.size()
	var length: float = step.length()
	if n < 3 or length <= 0.0: return Vector2.ZERO
	var axis: Vector2 = step / length
	var ends: float = (points[n - 1] - points[0]).dot(axis) * float(n) / float(n - 1)
	var median: float = median_travel(points, axis)
	var near: float = length * (0.5 if own_stride else ROOT_MOTION_STEP_TOLERANCE)
	if minf(absf(ends - length), absf(median - length)) <= near:
		if not own_stride: return step / float(n)
		return axis * minf(length, ends if absf(ends - length) <= near else median) / float(n)
	if maxf(ends, median) > near or median < -near: return step / float(n)
	return axis * minf(length, median) / float(n) if median >= ROOT_MOTION_MIN_TRAVEL else Vector2.ZERO

## Travel along `axis` over one loop: the median slope of all frame pairs.
static func median_travel(points: Array[Vector2], axis: Vector2) -> float:
	var n: int = points.size()
	var slopes: Array[float] = []
	for i: int in n:
		for j: int in range(i + 1, n): slopes.append((points[j] - points[i]).dot(axis) / float(j - i))
	slopes.sort()
	var middle: int = slopes.size() / 2
	return (slopes[middle] if slopes.size() % 2 == 1 else (slopes[middle - 1] + slopes[middle]) * 0.5) * float(n)

## Per-frame travel of a loop from its first to its last frame, or ZERO for an
## in-place cycle (see root_motion_endpoint_fit).
static func endpoint_root_motion(points: Array[Vector2]) -> Vector2:
	var n: int = points.size()
	if n < 3: return Vector2.ZERO
	var slope: Vector2 = (points[n - 1] - points[0]) / float(n - 1)
	if slope.length() * float(n) < ROOT_MOTION_MIN_TRAVEL: return Vector2.ZERO
	return slope

static func fit_root_motion(points: Array[Vector2]) -> Vector2:
	var n: int = points.size()
	if n < 3: return Vector2.ZERO
	var mean_k: float = float(n - 1) * 0.5
	var mean_p: Vector2 = Vector2.ZERO
	for p: Vector2 in points: mean_p += p
	mean_p /= float(n)
	var sxx: float = 0.0
	var sxy: Vector2 = Vector2.ZERO
	for k: int in n:
		sxx += (float(k) - mean_k) * (float(k) - mean_k)
		sxy += (points[k] - mean_p) * (float(k) - mean_k)
	var slope: Vector2 = sxy / sxx
	if slope.length() * float(n) < ROOT_MOTION_MIN_TRAVEL: return Vector2.ZERO
	var total: float = 0.0
	var residual: float = 0.0
	for k: int in n:
		total += (points[k] - mean_p).length_squared()
		residual += (points[k] - (mean_p + slope * (float(k) - mean_k))).length_squared()
	if total <= 0.0 or 1.0 - residual / total < ROOT_MOTION_MIN_R2: return Vector2.ZERO
	return slope

func source_role() -> String:
	return _role

func source_playback_mode() -> String:
	return _playback_mode

func installed() -> bool:
	# Existing renderer-readiness API; this is not a source-bank install/use receipt.
	return not _record.is_empty()

func cancel_source_attack() -> void:
	# Manual movement calls player.cancel_attack every tick, even without an attack.
	# Preserve the locomotion clock in that case.
	if not _source_attack and _role != "attack": return
	_source_attack = false
	_attack_completed = false
	_role = "idle"
	_clock = 0.0

var _applied_token: String = ""
var _applied_selected: Dictionary = {}
var _applied_layers: Array = []
var _applied_layer_count: int = -1
var _applied_hash: int = 0
var _applied_body_material: Material = null

## Forget the applied frame so the next advance re-applies every layer.
## --- Cached frame plans and composited draw groups (2026-11-16) -----------
## Production actors (the player, current523 monsters and their independent
## source children) set cached_frames. A reference frame is then planned ONCE
## per preview: every layer is verified by render_layer() and its style,
## visibility and texture are computed exactly as the per-layer path below
## computes them. Each draw group (body layers z0, effect layers z1) whose
## drawn layers are all MIX at alpha 1.0 with 0/255 texel alpha is shown as one
## composited texture from COMPOSITES (shared by every actor showing the same
## frame); any other group keeps its per-layer nodes with the planned values.
## Each later advance of a planned frame makes one recheck_layers() call (the
## same pins, admission and member size/mtime stamps that render_layer() checks
## on its warm path; a changed stamp re-hashes or rejects through
## render_layer()), instead of render_layer() plus style work per layer.
const COMPOSITES = preload("res://scripts/resources/actor_frame_composite_cache.gd")
const FRAME_PLAN_MAX: int = 512
const COMPANION_FRAME_PLAN_MAX: int = 16
static var cached_frames_enabled: bool = not "--twilight-actor-frame-cache-off" in OS.get_cmdline_user_args()
## Plans without compositing (every group keeps its nodes): diagnostics.
static var composite_groups_enabled: bool = not "--twilight-actor-composite-off" in OS.get_cmdline_user_args()
var cached_frames: bool = false
## Plans this preview keeps. A plan holds every layer texture of its frame, so
## many actors each holding FRAME_PLAN_MAX plans keep that many frames of
## textures alive (523.652 in town: app memory 2,158 MB and still growing).
## Actors shown in large numbers lower it.
var frame_plan_max: int = FRAME_PLAN_MAX
var _compose_frame_groups: bool = true
var _frame_plans: Dictionary = {} # applied frame hash -> plan, oldest first
var _cached_applied_plan: Dictionary = {}
var _cached_applied_translucent: bool = false
var _composite_nodes: Dictionary = {} # group -> Sprite2D

## Followers reuse draw plans while retaining their existing layer textures.
func use_companion_frame_plans() -> void:
	cached_frames = true
	frame_plan_max = COMPANION_FRAME_PLAN_MAX
	_compose_frame_groups = false

func _cached_frames_allowed() -> bool:
	# Shared effect texture budgets charge per-layer textures: keep that path.
	return cached_frames and cached_frames_enabled and _reference_texture_budget.is_empty()

func cached_frame_status() -> Dictionary:
	var groups: Dictionary = {}
	for group: String in _cached_applied_plan.get("groups", {}):
		groups[group] = _cached_applied_plan.groups[group].mode
	return {"active":not _cached_applied_plan.is_empty(),"plans":_frame_plans.size(),"groups":groups,"translucent":_cached_applied_translucent}

func _advance_cached_frame(selected: Dictionary, applied_hash: int, track: Dictionary) -> Dictionary:
	var plan: Variant = _frame_plans.get(applied_hash)
	var fresh: bool = false
	if not (plan is Dictionary and is_same(plan.selected, selected) and is_same(plan.nodes, _layers) and plan.node_count == _layers.size() and plan.screen_copy == SP2_COMPOSITOR.screen_copy_available and plan.mode == _playback_mode):
		var body_input: Dictionary = _reference_body_input(selected)
		plan = _build_frame_plan(selected, track, body_input.attributes, body_input.unresolved, body_input.verified)
		if plan.is_empty(): return {}
		plan["body_input"] = body_input
		_frame_plans.erase(applied_hash)
		while _frame_plans.size() >= maxi(1, frame_plan_max): _frame_plans.erase(_frame_plans.keys()[0])
		_frame_plans[applied_hash] = plan
		fresh = true
		FRAME_HITCH.count("preview.plan_built")
	# The plan already on screen was checked when it was applied; only a frame
	# change (another plan) rechecks its pins and member stamps.
	if not fresh and not is_same(plan, _cached_applied_plan):
		var checked: Dictionary = _reference_bank.recheck_layers(plan.stamps)
		if not checked.ok:
			_abort_reference_source(checked)
			return {}
	# A translucent actor (concealment: monster 0.15, player 0.5) draws its
	# layers one by one so overlapping layers keep their per-layer blending;
	# compositing is exact only for an opaque draw.
	var translucent: bool = _inherited_alpha() < 1.0
	var opacity_changed: bool = translucent != _cached_applied_translucent
	if not is_same(plan, _cached_applied_plan) or (opacity_changed and (plan.groups.body.mode == "composite" or plan.groups.effects.mode == "composite")):
		if not _apply_frame_plan(plan, translucent): return {}
	elif opacity_changed:
		# The engine propagates alpha directly to a plan's existing layer nodes.
		_cached_applied_translucent = translucent
	return plan

func _inherited_alpha() -> float:
	var alpha: float = modulate.a
	var node: Node = get_parent()
	while node is CanvasItem:
		alpha *= (node as CanvasItem).modulate.a
		node = node.get_parent()
	return alpha

## P13 shadow flags come from the parent body's draw. The cached frame key
## already includes the selected layers and the parent attachment's flags.
func _reference_body_input(selected: Dictionary) -> Dictionary:
	if _reference_attachment_parent.get("kind", "") == "shadow":
		var unresolved: bool = bool(_reference_attachment_parent.get("parent_draw_attributes_unresolved", true))
		return {"attributes":_reference_attachment_parent.get("parent_draw_attributes", []), "unresolved":unresolved,
			"verified":bool(_reference_attachment_parent.get("parent_draw_projection_verified", false)) and not unresolved}
	for layer: Dictionary in selected.layers:
		if layer.get("kind", "") != "body": continue
		var input: Dictionary = SP2_COMPOSITOR.attribute_input(layer)
		var projection: Variant = layer.get("source_attribute_projection")
		input.unresolved = input.unresolved or (not layer.has("source_attributes") and not layer.has("source_attribute_projection"))
		input["verified"] = projection is Dictionary and bool(projection.get("ok", false)) and not input.unresolved
		return input
	return {"attributes":[], "unresolved":true, "verified":false}

func _body_draw_spec(index: int, layer: Dictionary, track: Dictionary, body_attributes: Array, body_unresolved: bool, body_projection_verified: bool) -> Dictionary:
	# Mirrors the reference branch of the per-layer body loop.
	var is_body: bool = layer.get("kind") == "body"
	var spec: Dictionary = {"index":index,"layer":layer,"skip":false,"hidden":false,"material":null,"alpha":1.0,"kind_meta":layer.get("kind","body" if is_body else ""),"role_actor":track.get("source_sprite_id",_record.get("source_sprite_id",-1)),"layer_id":int(layer.get("layer_id",-1)),"position":Vector2(float(layer.offset[0]), float(layer.offset[1]))}
	var draw_layer: Dictionary = layer
	if is_body and _reference_attachment_parent.get("kind", "") == "shadow":
		draw_layer = layer.duplicate()
		draw_layer["kind"] = "shadow"
	var recovered: Dictionary = SP2_COMPOSITOR.style(draw_layer, body_attributes, body_unresolved, _playback_mode, body_projection_verified)
	var own_input: Dictionary = SP2_COMPOSITOR.attribute_input(layer)
	var fallback: Dictionary = SP2_COMPOSITOR.fallback_style(draw_layer,body_attributes,body_unresolved,_playback_mode,body_projection_verified)
	if recovered.is_empty() and (not fallback.is_empty() or not own_input.attributes.is_empty() or own_input.unresolved):
		var style: Dictionary = fallback if not fallback.is_empty() else POLICY.effect(own_input.attributes, _playback_mode)
		if (fallback.is_empty() and own_input.unresolved) or not bool(style.get("enabled", false)):
			spec.hidden = true
		else:
			spec.material = _blend_material(int(style.blend_mode))
			spec.alpha = float(style.alpha)
	spec["recovered"] = recovered
	return spec

func _effect_draw_spec(node: Sprite2D, effect: Dictionary, selected: Dictionary, body_attributes: Array, body_unresolved: bool, body_projection_verified: bool) -> Dictionary:
	# Mirrors the reference branch of the per-layer effect loop.
	var own_input: Dictionary = SP2_COMPOSITOR.attribute_input(effect)
	var fallback: Dictionary = SP2_COMPOSITOR.fallback_style(effect,body_attributes,body_unresolved,_playback_mode,body_projection_verified)
	var style: Dictionary = fallback if not fallback.is_empty() else POLICY.effect(own_input.attributes,_playback_mode)
	if fallback.is_empty() and own_input.unresolved: style = {"enabled":false,"reason":"source_attribute_inheritance_unverified"}
	var recovered: Dictionary = SP2_COMPOSITOR.style(effect, body_attributes, body_unresolved, _playback_mode, body_projection_verified)
	return {"node":node,"layer":effect,"position":Vector2(float(effect.offset[0]), float(effect.offset[1])),"pixel_path":INSTALL.resolve_file(_root, str(effect.path)),"source_frame":selected.source_frame,
		"drawn":bool(style.get("enabled", false)) or not recovered.is_empty(),"recovered":recovered,
		"material":_blend_material(int(style.get("blend_mode",CanvasItemMaterial.BLEND_MODE_MIX))) if recovered.is_empty() else null,
		"alpha":float(style.get("alpha",1.0)) if recovered.is_empty() else 1.0}

func _build_frame_plan(selected: Dictionary, track: Dictionary, body_attributes: Array, body_unresolved: bool, body_projection_verified: bool) -> Dictionary:
	var verify: Array = []
	var body: Array = []
	for index: int in range(mini(_layers.size(), selected.layers.size())):
		var layer: Dictionary = selected.layers[index]
		if layer.has("client_null"):
			body.append({"index":index,"skip":true})
			continue
		verify.append(layer)
		body.append(_body_draw_spec(index, layer, track, body_attributes, body_unresolved, body_projection_verified))
	var effects: Array = []
	var effect_nodes: Dictionary = {}
	var effects_composable: bool = true
	for effect: Dictionary in selected.get("effect_layers", []):
		if effect.has("client_null"): continue
		verify.append(effect)
		var node: Sprite2D = _effect_nodes.get(_effect_node_key(effect)) as Sprite2D
		if node == null: continue
		# One node drawn by two source entries keeps the sequential node path.
		if effect_nodes.has(node) or node.has_meta("observed_backbuffer") or node.z_index != 1: effects_composable = false
		effect_nodes[node] = true
		effects.append(_effect_draw_spec(node, effect, selected, body_attributes, body_unresolved, body_projection_verified))
	# Every planned layer is verified exactly as its first per-layer use is.
	var empty: Array[bool] = []
	for layer: Dictionary in verify:
		var verified: Dictionary = _reference_bank.render_layer(layer, false)
		if not verified.ok:
			_abort_reference_source(verified)
			return {}
		empty.append(bool(verified.get("empty", false)))
	var verified_index: int = 0
	for spec: Dictionary in body:
		if spec.skip: continue
		spec["empty"] = empty[verified_index]
		verified_index += 1
	for effect: Dictionary in selected.get("effect_layers", []):
		if effect.has("client_null"): continue
		var node: Sprite2D = _effect_nodes.get(_effect_node_key(effect)) as Sprite2D
		if node != null:
			for spec: Dictionary in effects:
				if is_same(spec.layer, effect): spec["empty"] = empty[verified_index]
		verified_index += 1
	var stamps: Dictionary = _reference_bank.member_stamps(verify)
	if not stamps.ok:
		_abort_reference_source(stamps)
		return {}
	var body_drawn: Array = []
	var body_composable: bool = true
	for spec: Dictionary in body:
		if spec.skip or spec.hidden: continue
		body_drawn.append(spec)
		if _layers[spec.index].z_index != 0: body_composable = false
	var effects_drawn: Array = []
	for spec: Dictionary in effects:
		if spec.drawn: effects_drawn.append(spec)
	# Tree order is the draw order of same-z siblings.
	effects_drawn.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.node.get_index() < b.node.get_index())
	var shown: Array = []
	for spec: Dictionary in body_drawn: shown.append(spec.layer)
	for spec: Dictionary in effects:
		if effect_nodes.has(spec.node) and spec.drawn: effect_nodes[spec.node] = false
	for effect: Dictionary in selected.get("effect_layers", []):
		var node: Sprite2D = _effect_nodes.get(_effect_node_key(effect)) as Sprite2D
		if node != null and effect_nodes.get(node, true) == false: shown.append(effect)
	var plan: Dictionary = {"selected":selected,"nodes":_layers,"node_count":_layers.size(),"screen_copy":SP2_COMPOSITOR.screen_copy_available,"mode":_playback_mode,"stamps":stamps,"body":body,"effects":effects,"shown":shown,"groups":{}}
	plan.groups["body"] = _group_plan("body", body_drawn, body_composable)
	plan.groups["effects"] = _group_plan("effects", effects_drawn, effects_composable)
	# Per-layer textures are needed only by groups that keep their nodes. The
	# per-layer path also assigns textures to style-hidden body layers.
	if plan.groups.body.mode == "nodes" and not _plan_body_textures(plan, true): return {}
	if plan.groups.effects.mode == "nodes" and not _plan_effect_textures(plan, true): return {}
	return plan

func _group_plan(group: String, drawn: Array, composable: bool) -> Dictionary:
	if not _compose_frame_groups: return {"mode":"nodes"}
	var items: Array = []
	for spec: Dictionary in drawn:
		if not spec.recovered.is_empty() or spec.alpha != 1.0 or SP2_COMPOSITOR.material_blend(spec.material) != CanvasItemMaterial.BLEND_MODE_MIX: composable = false
		if spec.position != Vector2(Vector2i(spec.position)): composable = false
		if not spec.empty: items.append({"layer":spec.layer,"offset":Vector2i(spec.position)})
	# A single layer gains nothing from a copy: it keeps its node and texture.
	if not composable or drawn.size() < 2 or not composite_groups_enabled: return {"mode":"nodes"}
	return {"mode":"composite","items":items,"key":COMPOSITES.key(_root, _reference_bank._manifest_sha, group, items) if not items.is_empty() else ""}

func _plan_body_textures(plan: Dictionary, verified_in_this_build: bool = false) -> bool:
	for spec: Dictionary in plan.body:
		if spec.skip: continue
		var texture: Texture2D = _plan_texture(spec.layer, verified_in_this_build)
		if texture == null: return false
		spec["texture"] = texture
	return true

func _plan_effect_textures(plan: Dictionary, verified_in_this_build: bool = false) -> bool:
	for spec: Dictionary in plan.effects:
		if not spec.drawn: continue
		var texture: Texture2D = _plan_texture(spec.layer, verified_in_this_build)
		if texture == null: return false
		spec["texture"] = texture
	return true

func _composite_node(group: String) -> Sprite2D:
	var sprite: Sprite2D = _composite_nodes.get(group) as Sprite2D
	if is_instance_valid(sprite): return sprite
	sprite = Sprite2D.new()
	sprite.name = "SourceComposite_" + group
	sprite.centered = false
	sprite.offset = cell_origin
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.z_index = 0 if group == "body" else 1
	sprite.hide()
	add_child(sprite)
	# Same tree slot as the nodes it replaces: after the effect nodes, before
	# the body layers and before any independent source child.
	if not _layers.is_empty(): move_child(sprite, _layers[0].get_index())
	_composite_nodes[group] = sprite
	return sprite

func _show_composite(plan: Dictionary, group: String) -> bool:
	var info: Dictionary = plan.groups[group]
	var sprite: Sprite2D = _composite_node(group)
	if str(info.key).is_empty():
		sprite.hide()
		return true
	var entry: Dictionary = COMPOSITES.lookup(info.key)
	if entry.is_empty():
		var started: int = FRAME_HITCH.now()
		var images: Array = []
		for item: Dictionary in info.items:
			# The composite is built only from pixels verified by this call.
			var rendered: Dictionary = _reference_bank.render_layer(item.layer, true)
			if not rendered.ok:
				_abort_reference_source(rendered)
				return false
			images.append({"image":rendered.image,"offset":item.offset})
		var composed: Dictionary = COMPOSITES.compose(images)
		if composed.is_empty():
			# Not exactly composable (texel alpha other than 0/255): keep nodes.
			info.mode = "nodes"
			sprite.hide()
			return _plan_body_textures(plan) if group == "body" else _plan_effect_textures(plan)
		var texture: ImageTexture = ImageTexture.create_from_image(composed.image)
		if texture == null:
			_abort_reference_source({"ok":false,"error":"Source composite texture allocation failed."})
			return false
		entry = COMPOSITES.store(info.key, texture, composed.origin, composed.image.get_width() * composed.image.get_height() * 4)
		FRAME_HITCH.detail("preview.composite_build", started)
	sprite.texture = entry.texture
	sprite.position = Vector2(entry.origin)
	sprite.show()
	return true

func _apply_frame_plan(plan: Dictionary, translucent: bool = false) -> bool:
	invalidate_applied_frame()
	var body_composite: bool = plan.groups.body.mode == "composite" and not translucent
	var effects_composite: bool = plan.groups.effects.mode == "composite" and not translucent
	if body_composite:
		if not _show_composite(plan, "body"): return false
		body_composite = plan.groups.body.mode == "composite"
	elif plan.groups.body.mode == "composite" and not plan.has("body_textures"):
		if not _plan_body_textures(plan): return false
		plan["body_textures"] = true
	if body_composite:
		for sprite: Sprite2D in _layers: sprite.visible = false
	else:
		if _composite_nodes.has("body"): _composite_nodes.body.hide()
		for index: int in range(_layers.size()):
			var node: Sprite2D = _layers[index]
			node.visible = index < plan.body.size()
			if not node.visible: continue
			var spec: Dictionary = plan.body[index]
			if spec.skip:
				node.hide()
				continue
			SP2_COMPOSITOR.reset(node)
			node.material = null
			node.modulate.a = 1.0
			node.set_meta("source_layer_kind",spec.kind_meta)
			node.set_meta("source_role_actor_id",spec.role_actor)
			if spec.hidden: node.hide()
			elif spec.material != null:
				node.material = spec.material
				node.modulate.a = spec.alpha
			node.set_meta("source_layer_id", spec.layer_id)
			node.texture = spec.texture
			node.position = spec.position
			if not spec.recovered.is_empty(): SP2_COMPOSITOR.apply(node, spec.recovered)
	for effect_node: Sprite2D in _effect_nodes.values(): effect_node.hide()
	if effects_composite:
		if not _show_composite(plan, "effects"): return false
		effects_composite = plan.groups.effects.mode == "composite"
	elif plan.groups.effects.mode == "composite" and not plan.has("effect_textures"):
		if not _plan_effect_textures(plan): return false
		plan["effect_textures"] = true
	if not effects_composite:
		if _composite_nodes.has("effects"): _composite_nodes.effects.hide()
		for spec: Dictionary in plan.effects:
			var node: Sprite2D = spec.node
			node.set_meta("source_layer_id",int(spec.layer.layer_id))
			node.position = spec.position
			node.set_meta("source_pixel_path", spec.pixel_path)
			node.set_meta("source_frame", spec.source_frame)
			if not spec.drawn: continue
			SP2_COMPOSITOR.reset(node)
			if spec.recovered.is_empty():
				node.material = spec.material
				node.modulate.a = spec.alpha
			node.texture = spec.texture
			if not spec.recovered.is_empty(): SP2_COMPOSITOR.apply(node, spec.recovered)
			node.show()
	_cached_applied_plan = plan
	_cached_applied_translucent = translucent
	return true

## Back to the per-layer path (flag off or a texture budget was attached).
func _leave_cached_frames() -> void:
	for sprite: Variant in _composite_nodes.values():
		if is_instance_valid(sprite): sprite.hide()
	_cached_applied_plan = {}
	invalidate_applied_frame()

func invalidate_applied_frame() -> void:
	_applied_token = ""
	_applied_selected = {}
	_applied_hash = 0

func advance_source(delta: float, state: String, facing: int, sequence: int, gameplay_active: bool) -> void:
	# Diagnostic bank requests still require explicit source dispatch. A typed card
	# request uses this existing host motion clock, without source gameplay events.
	if _reference_bank != null and _reference_card_context.is_empty(): return
	if not installed(): return
	source_facing = facing
	if sequence != _sequence and (gameplay_active or state in ["attack", "recovery"]) and _playback_tracks.has("attack"):
		_sequence = sequence
		_source_attack = true
		_attack_completed = false
		_role = "attack"
		_clock = 0.0
	var requested: String = state if state in ["walk", "run", "hit"] else "idle"
	if _source_attack:
		requested = "attack"
	elif gameplay_active and _attack_completed:
		requested = "attack"
	if requested in ["walk", "run"] and not _playback_tracks.has(requested) and _playback_tracks.has("walk"):
		requested = "walk" # The displayed native action remains WALK, never a fabricated RUN track.
	if not _playback_tracks.has(requested): requested = "idle"
	if requested != _role:
		# Walk and run loops are both one cell long (same frame count and
		# timing): keep the step phase so the feet do not restart mid-step.
		var keep_phase: bool = _role in ["walk", "run"] and requested in ["walk", "run"]
		_role = requested
		if not keep_phase: _clock = 0.0
		_annotation_clock = -0.000000001
	_advance_selected_source(delta, source_direction_for(facing))

## Stored source direction (0..7) shown for TWILIGHT facing8 (clockwise from E:
## E, SE, S, SW, W, NW, N, NE). The 523 player walk 15282 and its SpriteRun run
## 15284 both store NW, N, NE, E, SE, S, SW, W as directions 0..7: each
## direction's own frames travel that way (cooked anchors, one loop = one cell;
## tests/heading_8dir_walk_run_test.gd). Visual inspection maps front bit5 to
## game S2.
static func source_direction_for(facing8: int) -> int:
	return posmod(facing8 + 3, 8)

func _advance_selected_source(delta: float, source_direction: int) -> void:
	var is_reference: bool = _reference_bank != null
	_clock += maxf(0.0, delta)
	var track: Dictionary = _playback_tracks[_role]
	var frames: Array = track.directions[source_direction]
	var static_track: bool = bool(track.get("static_pending_timing", false))
	var total: float = 1.0
	if not static_track:
		if _cooked != null:
			total = track.direction_totals[source_direction]
		else:
			var totals: Variant = _prepared_direction_totals.get(_role)
			if totals is PackedFloat64Array:
				total = totals[source_direction]
			else:
				total = 0.0
				for item: Dictionary in frames: total += PRESENTATION.duration(item)
	var time: float = fmod(_clock, total) if bool(track.loop) else minf(_clock, total)
	# Floating boundary tolerance only; never hold a short pose for a render frame.
	var boundary_epsilon: float = 0.000000001 if frames[0].has("presentation_duration") else 0.0
	if bool(track.loop) and total - time <= boundary_epsilon: time = 0.0
	var selected: Dictionary = frames[0] if static_track else frames[-1]
	var selected_index: int = 0 if static_track else frames.size() - 1
	var scan_index: int = 0
	# A cooked track carries its frames' durations as plain numbers: the same
	# walk without a call for every pose before the shown one.
	var durations: PackedFloat64Array = track.direction_durations[source_direction] if _cooked != null and not static_track and track.has("direction_durations") else PackedFloat64Array()
	var packed: bool = durations.size() == frames.size()
	if packed:
		for item_duration: float in durations:
			if time + boundary_epsilon < item_duration:
				selected = frames[scan_index]
				selected_index = scan_index
				break
			time -= item_duration
			scan_index += 1
	for item: Dictionary in ([] if static_track or packed else frames):
		var item_duration: float = preload("res://scripts/animation/source_presentation_policy.gd").duration(item)
		if time + boundary_epsilon < item_duration:
			selected = item
			selected_index = scan_index
			break
		time -= item_duration
		scan_index += 1
	var loop_position: float = float(selected_index)
	if not static_track and bool(track.loop) and _role in ["walk", "run"]:
		var shown: float = preload("res://scripts/animation/source_presentation_policy.gd").duration(selected)
		if shown > 0.0: loop_position += clampf(time / shown, 0.0, 1.0)
	_apply_walk_root_motion(track, frames, source_direction, loop_position, static_track)
	if _cooked == null and selected_index < _aura_travel.size(): position = -_aura_travel[selected_index][0] * scale
	if (_reference_bank == null or not _reference_card_context.is_empty()) and _role == "attack" and (static_track or _clock >= total):
		_source_attack = false
		_attack_completed = true
	last_source_frame = int(selected.source_frame)
	if _cooked != null:
		# Cooked actor: the same clock and frame choice as above, then the
		# frame's recorded draw state, with page reads only on cache misses.
		var ended: bool = not static_track and not bool(track.loop) and _clock >= total
		var state: int = COOKED_STORE.state_for(_cooked_entry, _role, source_direction, int(selected.get("cooked_index", 0)), time, ended)
		if state >= 0 and state != _cooked_state and COOKED_STORE.apply_state(self, _cooked_sprites, _cooked, state):
			_cooked_state = state
			if selected_index < _aura_travel.size():
				for layer: int in _aura_travel[selected_index].size(): _cooked_sprites[layer].position -= _aura_travel[selected_index][layer]
		if not _page_plan.is_empty() and not bool(track.loop) and _page_plan.states.size() > 1: _read_pages_ahead(state)
		if _is_overlay and not bool(track.loop) and not static_track and _clock >= total:
			queue_free()
		return
	var token: String = "%s:%d:%d:%d" % [_role, int(selected.source_group), int(selected.source_frame), source_direction]
	# The same selected frame (same track objects, layers and token) was
	# already applied: styles, textures and positions are unchanged, so only the
	# clock, events and child sources advance. The host calls this every
	# physics tick (30/s) while frames change far less often (2026-11-15 phone:
	# player 136 ms of CPU per second).
	# Reference banks verify bytes when a frame is applied, not on every tick
	# of the same frame. Actors with cached_frames use the frame plan below:
	# one recheck_layers() when the shown plan changes.
	# Contents too, not only identities: frame and parent data can be edited in
	# place. Dictionary.hash() is one native call over the whole frame.
	var hash_started: int = FRAME_HITCH.now()
	var applied_hash: int = hash([selected, _reference_attachment_parent, _source_body_style, _playback_mode])
	FRAME_HITCH.detail("preview.hash", hash_started)
	var unchanged: bool = token == _applied_token and is_same(selected, _applied_selected) and applied_hash == _applied_hash and is_same(_layers, _applied_layers) and _applied_layer_count == _layers.size() and is_same(_applied_body_material, _source_body_material)
	if is_reference and _cached_frames_allowed():
		# Cached frame plan: styles, textures and draw groups of this exact
		# frame were computed (and every layer verified by render_layer) once;
		# each advance rechecks pins/admission/member stamps once per frame.
		var cached_started: int = FRAME_HITCH.now()
		var plan: Dictionary = _advance_cached_frame(selected, applied_hash, track)
		FRAME_HITCH.detail("preview.cached", cached_started)
		if plan.is_empty(): return
		_last_token = token
		if not static_track and not _reference_card_context.is_empty(): _dispatch_reference_overlays(frames,track,total,source_direction)
		if _is_overlay and not bool(track.loop) and not static_track and _clock >= total:
			queue_free()
		var input: Dictionary = plan.body_input
		_finish_reference_advance(delta,source_direction,track,input.attributes,input.unresolved,input.verified,plan.shown)
		return
	if not _cached_applied_plan.is_empty():
		_leave_cached_frames()
		unchanged = false
	var body_attributes: Array = []
	var body_attributes_unresolved: bool = true
	var body_projection_verified: bool = false
	if is_reference:
		var body_input: Dictionary = _reference_body_input(selected)
		body_attributes = body_input.attributes
		body_attributes_unresolved = body_input.unresolved
		body_projection_verified = body_input.verified
	# An unchanged frame (same token, same selected objects and the same deep
	# hash of the frame, parent attachment, body style and mode) is already on
	# screen exactly: its effects, styles and textures were verified when the
	# frame was applied. Nothing is re-read or re-verified until the frame
	# changes (user decision 2026-12-04: verify changed frames only; a changed
	# or deleted original is rejected when the next frame that reads it is
	# applied).
	var skip_effects: bool = unchanged
	if not skip_effects:
		for effect_node: Sprite2D in _effect_nodes.values(): effect_node.hide()
	for effect: Dictionary in ([] if skip_effects else selected.get("effect_layers", [])):
		if effect.has("client_null"): continue
		# First use must prime the verified member key before the shared texture
		# lookup. Once this view owns the texture, _source_texture alone rechecks
		# the member on every draw; no duplicate warm validation is needed.
		var preverified: bool = is_reference and not _textures.has(str(effect.get("texture_key",effect.get("path",""))))
		if preverified:
			var verified: Dictionary = _reference_bank.render_layer(effect, false)
			if not verified.ok:
				_abort_reference_source(verified)
				return
		var node: Sprite2D = _effect_nodes.get(_effect_node_key(effect)) as Sprite2D
		if node == null:
			if is_reference and not preverified:
				var verified: Dictionary = _reference_bank.render_layer(effect, false)
				if not verified.ok:
					_abort_reference_source(verified)
					return
			continue
		node.set_meta("source_layer_id",int(effect.layer_id))
		node.position = Vector2(float(effect.offset[0]), float(effect.offset[1]))
		node.set_meta("source_pixel_path", INSTALL.resolve_file(_root, str(effect.path)))
		node.set_meta("source_frame", selected.source_frame)
		# Explicit host compatibility, with original attr and strict-mode behavior retained.
		var style: Dictionary = node.get_meta("compatibility_style", {})
		if is_reference:
			var own_input: Dictionary = SP2_COMPOSITOR.attribute_input(effect)
			var fallback: Dictionary = SP2_COMPOSITOR.fallback_style(effect,body_attributes,body_attributes_unresolved,_playback_mode,body_projection_verified)
			style = fallback if not fallback.is_empty() else POLICY.effect(own_input.attributes,_playback_mode)
			if fallback.is_empty() and own_input.unresolved: style = {"enabled":false,"reason":"source_attribute_inheritance_unverified"}
		var recovered: Dictionary = SP2_COMPOSITOR.style(effect, body_attributes, body_attributes_unresolved, _playback_mode, body_projection_verified) if is_reference else {}
		if bool(style.get("enabled", false)) or not recovered.is_empty():
			if is_reference:
				SP2_COMPOSITOR.reset(node)
				if recovered.is_empty():
					node.material = _blend_material(int(style.get("blend_mode",CanvasItemMaterial.BLEND_MODE_MIX)))
					node.modulate.a = float(style.get("alpha",1.0))
			var texture: Texture2D = _source_texture(effect)
			if texture == null and is_reference: return
			if texture != null:
				node.texture = texture
				if not recovered.is_empty(): SP2_COMPOSITOR.apply(node, recovered)
				node.show()
		elif is_reference and not preverified:
			# Hidden/unresolved effects still reject changed source bytes. Drawn
			# effects are already verified by _source_texture, including cache hits.
			var verified: Dictionary = _reference_bank.render_layer(effect, false)
			if not verified.ok:
				_abort_reference_source(verified)
				return
	if token != _last_token:
		_last_token = token
		var event: Dictionary = {"role":_role,"source_frame":selected.source_frame,"source_group":selected.source_group,"direction":source_direction,"effect_layers":selected.get("effect_layers", [])}
		if not is_reference: native_effect_frame.emit(event)

	if not static_track and not is_reference: _dispatch_annotations(frames, track, total, source_direction)
	if not static_track and is_reference and not _reference_card_context.is_empty(): _dispatch_reference_overlays(frames,track,total,source_direction)
	if _is_overlay and not bool(track.loop) and not static_track and _clock >= total:
		queue_free()
	var layers_started: int = FRAME_HITCH.now()
	for index: int in range(0 if unchanged else _layers.size()):
		_layers[index].visible = index < selected.layers.size()
		if not _layers[index].visible: continue
		var layer: Dictionary = selected.layers[index]
		if layer.has("client_null"):
			_layers[index].hide()
			continue
		if is_reference: SP2_COMPOSITOR.reset(_layers[index])
		var is_body: bool = layer.get("kind") == "body" if is_reference else int(layer.get("layer_id", -1)) == int(_record.get("body_id", _record.get("source_sprite_id", -2)))
		_layers[index].material = _source_body_material if is_body and not is_reference else null
		_layers[index].modulate.a = float(_source_body_style.get("alpha", 1.0)) if is_body and not is_reference and _source_body_material != null else 1.0
		_layers[index].set_meta("source_layer_kind",layer.get("kind","body" if is_body else ""))
		_layers[index].set_meta("source_role_actor_id",track.get("source_sprite_id",_record.get("source_sprite_id",-1)))
		var draw_layer: Dictionary = layer
		if is_reference and is_body and _reference_attachment_parent.get("kind", "") == "shadow":
			draw_layer = layer.duplicate()
			draw_layer["kind"] = "shadow"
		var recovered: Dictionary = SP2_COMPOSITOR.style(draw_layer, body_attributes, body_attributes_unresolved, _playback_mode, body_projection_verified) if is_reference else {}
		var own_input: Dictionary = SP2_COMPOSITOR.attribute_input(layer) if is_reference else {}
		var fallback: Dictionary = SP2_COMPOSITOR.fallback_style(draw_layer,body_attributes,body_attributes_unresolved,_playback_mode,body_projection_verified) if is_reference else {}
		if recovered.is_empty() and is_reference and (not fallback.is_empty() or not own_input.attributes.is_empty() or own_input.unresolved):
			var style: Dictionary = fallback if not fallback.is_empty() else POLICY.effect(own_input.attributes, _playback_mode)
			if (fallback.is_empty() and own_input.unresolved) or not bool(style.get("enabled", false)):
				_layers[index].hide()
			else:
				_layers[index].material = _blend_material(int(style.blend_mode))
				_layers[index].modulate.a = float(style.alpha)
		_layers[index].set_meta("source_layer_id", int(layer.get("layer_id", -1)))
		var texture: Texture2D = _source_texture(layer)
		if texture == null: return
		_layers[index].texture = texture
		_layers[index].position = Vector2(float(layer.offset[0]), float(layer.offset[1]))
		if not recovered.is_empty(): SP2_COMPOSITOR.apply(_layers[index], recovered)
	FRAME_HITCH.detail("preview.layers_same" if unchanged else "preview.layers", layers_started)
	if not unchanged:
		_applied_token = token
		_applied_selected = selected
		_applied_layers = _layers
		_applied_layer_count = _layers.size()
		_applied_hash = applied_hash
		_applied_body_material = _source_body_material
	if _reference_bank != null:
		var shown_layers: Array = []
		for index: int in range(selected.layers.size()):
			if _layers[index].visible: shown_layers.append(selected.layers[index])
		for layer: Dictionary in selected.get("effect_layers", []):
			var node: Sprite2D = _effect_nodes.get(_effect_node_key(layer)) as Sprite2D
			if node != null and node.visible: shown_layers.append(layer)
		_finish_reference_advance(delta,source_direction,track,body_attributes,body_attributes_unresolved,body_projection_verified,shown_layers)

## Independent source children and the diagnostic frame inputs of one reference
## advance (shared by the per-layer and the cached-frame paths).
func _finish_reference_advance(delta: float, source_direction: int, track: Dictionary, body_attributes: Array, body_attributes_unresolved: bool, body_projection_verified: bool, shown_layers: Array) -> void:
	var children_started: int = FRAME_HITCH.now()
	var source_children_ready: bool = _advance_reference_children(delta,source_direction,body_attributes,body_attributes_unresolved,body_projection_verified)
	FRAME_HITCH.detail("preview.children", children_started)
	if not source_children_ready and not _reference_texture_budget.is_empty():
		var problem: Dictionary = _reference_child_problem.duplicate(true)
		_abort_reference_source(problem)
		return
	var card_consumer: bool = not _reference_card_context.is_empty() or not _reference_overlay_parent.is_empty() or not _reference_attachment_parent.is_empty()
	var consumer: String = str(_reference_card_context.get("consumer",_reference_overlay_parent.get("consumer",_reference_attachment_parent.get("consumer",""))))
	var purpose: String = "existing_npc_consumer" if consumer == "npc" else "existing_card_consumer"
	if not _reference_attachment_parent.is_empty(): purpose = "existing_npc_independent_source_layer" if consumer == "npc" else "existing_card_independent_source_layer"
	elif not _reference_overlay_parent.is_empty(): purpose = "existing_npc_source_overlay" if consumer == "npc" else "existing_card_source_overlay"
	elif not card_consumer: purpose = "diagnostic_reference_preview"
	if consumer in ["spell_effect","global_effect","item_effect","invoke_effect"]: purpose = "existing_typed_effect_source_layer" if not _reference_attachment_parent.is_empty() else "existing_typed_source_effect"
	if consumer == "awakening": purpose = "existing_awakening_source_layer" if not _reference_attachment_parent.is_empty() else "existing_enabled_source_awakening"
	var scene: Node = get_tree().current_scene if is_inside_tree() else null
	var in_main: bool = card_consumer and scene != null and scene.scene_file_path == "res://Main.tscn" and scene.is_ancestor_of(self)
	_reference_frame_inputs = {"purpose":purpose,"consumer":consumer,"card":_reference_card_context,"overlay":_reference_overlay_parent,"attachment":_reference_attachment_parent,"role":_role,"track":track,"record_sprite_id":_record.source_sprite_id,"direction":source_direction,"layers":shown_layers,"in_main":in_main}

func _shown_source_provenance(layer: Dictionary, attachment: Dictionary) -> Dictionary:
	var provenance: Dictionary = layer.frame_provenance.duplicate(true)
	var instance: Variant = layer.get("source_layer_instance_key")
	if instance is String and not instance.is_empty():
		provenance["source_layer_instance_key"] = instance
	if attachment.has("source_binding_id"):
		provenance["parent_source_binding_id"] = attachment.source_binding_id
		provenance["parent_reference_instance_ids"] = attachment.get("reference_instance_ids",[]).duplicate()
		provenance["parent_source_reference_instances"] = attachment.get("source_reference_instances",[]).duplicate(true)
		provenance["native_reference_multiplicity_verified"] = false
	return provenance

func _advance_reference_children(delta: float, stored_direction: int, parent_attributes: Array = [], parent_unresolved: bool = true, parent_projection_verified: bool = false) -> bool:
	var lineage: Dictionary = _reference_card_context if not _reference_card_context.is_empty() else (_reference_attachment_parent if not _reference_attachment_parent.is_empty() else _reference_overlay_parent)
	if lineage.is_empty(): lineage = _reference_capture_lineage
	if lineage.is_empty(): return true
	_reference_child_problem.clear()
	var ready: bool = true
	if _reference_child_role != _role:
		for child: Node2D in _reference_source_children.values():
			if is_instance_valid(child): child.free()
		_reference_source_children.clear()
		_reference_child_role = _role
	var ancestors: Array = lineage.get("ancestor_actor_ids",[]).duplicate()
	ancestors.append(int(_record.source_sprite_id))
	var active_parent_actor: int = int(_playback_tracks[_role].get("source_sprite_id",_record.source_sprite_id))
	if not active_parent_actor in ancestors: ancestors.append(active_parent_actor)
	if ancestors.size() >= 16:
		_reference_child_problem = {"ok":false,"error":"Independent source layer ancestry exceeds the bounded source contract."}
		return false
	for attachment: Dictionary in _record.get("independent_source_layers",{}).get(_role,[]):
		if int(attachment.target_sprite_id) in ancestors:
			_reference_child_problem = {"ok":false,"error":"Independent source layer ancestry contains a cycle."}
			ready = false
			continue
		var key: String = "%s:%d:%d:%d:%s" % [str(attachment.kind),int(attachment.from_sprite_id),int(attachment.target_sprite_id),int(attachment.child_action_id),str(attachment.get("source_binding_id",""))]
		var child: Variant = _reference_source_children.get(key)
		if child == null:
			child = get_script().new()
			child.cell_origin = cell_origin
			child.playback_mode_override = _playback_mode
			child.cached_frames = cached_frames
			child.frame_plan_max = frame_plan_max
			child._compose_frame_groups = _compose_frame_groups
			add_child(child)
			if not child._configure_reference_bank(_manifest_path,str(lineage.get("manifest_sha256","")),int(attachment.target_sprite_id),{"source_layer":int(attachment.child_action_id)},{"source_layer":bool(_playback_tracks[_role].loop)},"source_layer","overlay") or child._playback_tracks.source_layer.get("source_action_key","") != attachment.child_source_action_key:
				_reference_child_problem = child.reference_bank_status.duplicate(true)
				_reference_child_problem["ok"] = false
				if str(_reference_child_problem.get("error","")).is_empty(): _reference_child_problem["error"] = "Independent source layer action identity differs."
				ready = false
				child.free()
				continue
			child._reference_texture_budget = _reference_texture_budget
			child._reference_attachment_parent = {"request_key":lineage.get("request_key",""),"consumer":lineage.get("consumer",""),"manifest_sha256":lineage.get("manifest_sha256",""),"ancestor_actor_ids":ancestors.duplicate(),"kind":attachment.kind,"source_actor_id":active_parent_actor,"source_action_id":_playback_tracks[_role].source_action_id,"source_declaration":attachment.source_declaration.duplicate(true),"host_policy":attachment.dispatch_policy}
			if attachment.has("source_binding_id"):
				child._reference_attachment_parent["source_binding_id"] = attachment.source_binding_id
				child._reference_attachment_parent["reference_instance_ids"] = attachment.get("reference_instance_ids",[]).duplicate()
				child._reference_attachment_parent["source_reference_instances"] = attachment.get("source_reference_instances",[]).duplicate(true)
				child._reference_attachment_parent["native_reference_multiplicity_verified"] = false
			child.z_index = -1 if attachment.kind == "shadow" else 1
			_reference_source_children[key] = child
		child._reference_attachment_parent["parent_draw_attributes"] = parent_attributes.duplicate()
		child._reference_attachment_parent["parent_draw_attributes_unresolved"] = parent_unresolved
		child._reference_attachment_parent["parent_draw_projection_verified"] = parent_projection_verified
		# This advances the child's own source tokens/FPS, independently of the
		# parent's selected token index. Only the explicit host role starts it.
		if not child.advance_reference_source(delta,"source_layer",stored_direction):
			_reference_child_problem = child.reference_bank_status.duplicate(true)
			_reference_child_problem["ok"] = false
			if str(_reference_child_problem.get("error","")).is_empty(): _reference_child_problem["error"] = "Independent source layer frame is unavailable."
			# A rejected child can no longer advance. Drop it so the next
			# frame can admit it again from the currently verified source.
			_reference_source_children.erase(key)
			child.free()
			ready = false
	return ready

func _release_reference_texture_charges() -> void:
	var released: int = 0
	for charge: Variant in _reference_texture_charges.values(): released += int(charge)
	if not _reference_texture_budget.is_empty():
		_reference_texture_budget["used"] = maxi(0,int(_reference_texture_budget.get("used",0))-released)
	_reference_texture_charges.clear()

func _release_shared_textures() -> void:
	for key: String in _texture_leases:
		SHARED_ASSETS.release("texture", str(_texture_leases[key]), _asset_owner)
	_texture_leases.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		release_cooked_warm()
		_release_reference_texture_charges()
		_release_shared_textures()

func _abort_reference_source(problem: Dictionary) -> void:
	var one_shot: bool = _is_overlay
	clear()
	reference_bank_status = problem
	if one_shot and is_inside_tree(): queue_free()

func _plan_texture(layer: Dictionary, verified_in_this_build: bool) -> Texture2D:
	# The node-only plan just verified this exact layer with render_layer().
	# Only a texture already owned by this preview may skip that duplicate
	# synchronous verification. New/shared texture acquisition and later plan
	# fallback still use the existing pin, member and texture-budget path.
	if verified_in_this_build:
		var key: String = str(layer.get("texture_key", layer.get("path", "")))
		if _textures.has(key): return _textures[key] as Texture2D
	return _source_texture(layer)

func _source_texture(layer: Dictionary) -> Texture2D:
	var key: String = str(layer.get("texture_key", layer.get("path", "")))
	if _reference_bank != null:
		var member: String = str(layer.get("member", ""))
		var shared_key: String = ""
		if not _textures.has(key):
			shared_key = SHARED_ASSETS.rendered_key(_reference_bank.parsed_asset_key(member),int(layer.get("group_bit",-1)),int(layer.get("frame_index",-1)))
		# Per-actor admission, pins and member bytes are always rechecked here;
		# pixels are only decoded when no identical shared frame exists.
		var need_pixels: bool = not _textures.has(key) and not SHARED_ASSETS.has_entry("texture",shared_key)
		var result: Dictionary = _reference_bank.render_layer(layer, need_pixels)
		if not result.ok:
			_abort_reference_source(result)
			return null
		if not _textures.has(key):
			# The key the bank verified on this very call decides sharing.
			var verified_key: String = SHARED_ASSETS.rendered_key(_reference_bank.parsed_asset_key(member),int(layer.get("group_bit",-1)),int(layer.get("frame_index",-1)))
			var shared: bool = not need_pixels and verified_key == shared_key and SHARED_ASSETS.has_entry("texture",verified_key)
			if not shared and not result.has("image"):
				result = _reference_bank.render_layer(layer, true)
				if not result.ok:
					_abort_reference_source(result)
					return null
			var charge: int = SHARED_ASSETS.entry_bytes("texture",verified_key) if shared else int(result.image.get_width())*int(result.image.get_height())*4
			var used: int = int(_reference_texture_budget.get("used",0))
			var limit: int = int(_reference_texture_budget.get("limit",0))
			if limit > 0 and charge > limit-used-int(_reference_texture_budget.get("reserved",0)):
				var problem: Dictionary = {"ok":false,"reason":"source_texture_budget_exceeded","error":"Source effect texture cache would exceed its shared owner budget.","texture_budget_limit_bytes":limit,"texture_budget_used_bytes":used,"texture_allocation_bytes":charge}
				_abort_reference_source(problem)
				return null
			var texture: Texture2D = SHARED_ASSETS.acquire("texture",verified_key,_asset_owner) as Texture2D if shared else null
			if texture == null and not result.has("image"):
				result = _reference_bank.render_layer(layer, true)
				if not result.ok:
					_abort_reference_source(result)
					return null
			if texture == null:
				var reservation: int = SHARED_ASSETS.reserve("texture",verified_key,charge)
				var upload_started: int = FRAME_HITCH.now()
				texture = ImageTexture.create_from_image(result.image)
				# API elapsed time, not a GPU-completion fence.
				FRAME_HITCH.detail("sp2.texture_create", upload_started)
				if texture == null:
					SHARED_ASSETS.cancel(reservation)
					_abort_reference_source({"ok":false,"error":"Source effect texture allocation failed."})
					return null
				FRAME_HITCH.count("sp2.texture_created")
				texture = SHARED_ASSETS.complete(reservation,texture,charge,_asset_owner) as Texture2D
			if SHARED_ASSETS.holds("texture",verified_key,_asset_owner): _texture_leases[key] = verified_key
			_textures[key] = texture
			if not _reference_texture_budget.is_empty():
				_reference_texture_budget["used"] = used+charge
				_reference_texture_charges[key] = charge
	elif not _textures.has(key):
		var image: Image = Image.load_from_file(INSTALL.resolve_file(_root, str(layer.path)))
		if image != null and not image.is_empty(): _textures[key] = ImageTexture.create_from_image(image)
	return _textures.get(key) as Texture2D

func attachment_status() -> Dictionary:
	if _cooked != null:
		var recorded: Dictionary = _cooked_entry.get("attachment_status",{}).duplicate(true)
		recorded["cooked_actor"] = true
		return recorded
	var active: int = 0
	for node: Sprite2D in _effect_nodes.values():
		if bool(node.get_meta("compatibility_style", {}).get("enabled", false)): active += 1
	var pending: int = 0
	var origins: Dictionary = {}
	var presentation_observations: Array = []
	var compositors: Array = []
	var source_nodes: Array = _layers.duplicate()
	source_nodes.append_array(_effect_nodes.values())
	for node: Sprite2D in source_nodes:
		if node.visible and node.has_meta("source_compositor"):
			var entry: Dictionary = {"layer_id":node.get_meta("source_layer_id",-1),"style":node.get_meta("source_compositor").duplicate()}
			if node.has_meta("source_layer_instance_key"):entry["source_layer_instance_key"] = node.get_meta("source_layer_instance_key")
			compositors.append(entry)
	for track: Dictionary in _playback_tracks.values():
		if bool(track.static_pending_timing): pending += 1
		origins[str(track.timing_origin)] = int(origins.get(str(track.timing_origin), 0)) + 1
		if track.has("presentation_observation"): presentation_observations.append(track.presentation_observation.duplicate(true))
	return {"recovered_source_compositors":compositors,"source_layer_nodes":_effect_nodes.size(),"active_compatibility_layers":active,"mode":_playback_mode,"unresolved_tracks":pending,"timing_origins":origins,"M_visual_equivalence_verified":false,"native_pixels":true,"presentation_observations":presentation_observations,"user_reference_exclusions":reference_exclusion_status.duplicate(true),"source_weapon_selection":source_weapon_status.duplicate(true)}

## One read-only material per blend mode, shared by every reference layer
## (a new material per layer per frame used to be allocated here). Multiply
## (original attr128) is the compositor's copy-free multiply material.
static func _blend_material(blend_mode: int) -> Material:
	return SP2_COMPOSITOR.blend_material(blend_mode)

static var _target_pattern: RegEx = null
static func _overlay_target_pattern() -> RegEx:
	if _target_pattern == null:
		_target_pattern = RegEx.new()
		_target_pattern.compile("\\](\\d+)")
	return _target_pattern

func _init() -> void:
	native_annotations.connect(_on_source_annotation)

func _process(delta: float) -> void:
	if _is_overlay:
		var feedback: bool = _reference_overlay_parent.get("consumer") in COMBAT_FEEDBACK_CONSUMERS
		if feedback: delta = minf(delta, FEEDBACK_MAX_STEP)
		if _reference_bank != null: advance_reference_source(delta,"idle",_overlay_facing)
		else: advance_source(delta, "idle", _overlay_facing, 0, false)
		if _caption_anchor.is_finite(): _align_combat_caption()
		if feedback and _reference_overlay_parent.get("consumer") in CRITICAL_CONSUMERS: note_feedback_drawn()

## Counts this rendered frame when the critical overlay has a visible layer
## with pixels (no texture readback: textured, non-empty region, not fully
## transparent, visible in the tree).
func note_feedback_drawn() -> bool:
	if is_queued_for_deletion() or not is_visible_in_tree() or modulate.a <= 0.0: return false
	var sprites: Array = []
	if _cooked != null: sprites.append_array(_cooked_sprites)
	else:
		sprites.append_array(_layers)
		sprites.append_array(_effect_nodes.values())
		sprites.append_array(_composite_nodes.values())
	var offscreen: bool = false
	for value: Variant in sprites:
		var sprite: Sprite2D = value as Sprite2D
		if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.texture == null: continue
		if sprite.modulate.a <= 0.0 or sprite.self_modulate.a <= 0.0: continue
		if sprite.region_enabled and not sprite.region_rect.has_area(): continue
		if not sprite.region_enabled and not sprite.get_rect().has_area(): continue
		if not _on_screen(sprite):
			offscreen = true
			continue
		feedback_drawn_frames += 1
		feedback_shown_frames[last_source_frame] = true
		return true
	if offscreen: feedback_offscreen_frames += 1
	return false

## The sprite lies inside the visible part of its viewport (the Android
## render-scale SubViewport shares this canvas and follows its transform).
static func _on_screen(sprite: Sprite2D) -> bool:
	var viewport: Viewport = sprite.get_viewport()
	if viewport == null: return false
	var bounds: Rect2 = sprite.get_global_transform_with_canvas() * sprite.get_rect()
	return bounds.has_area() and bounds.intersects(viewport.get_visible_rect())

static func sprite_world_bounds(sprite: Sprite2D) -> Rect2:
	if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.texture == null or sprite.modulate.a <= 0.0:
		return Rect2()
	return sprite.get_global_transform() * sprite.get_rect()

func _sprite_bounds(sprites: Array, body_only: bool = false) -> Rect2:
	var bounds := Rect2()
	for sprite: Sprite2D in sprites:
		if body_only and (sprite.z_index != 0 or sprite.get_meta("source_layer_kind", "body") == "shadow"): continue
		var rect: Rect2 = sprite_world_bounds(sprite)
		if rect.has_area(): bounds = bounds.merge(rect) if bounds.has_area() else rect
	return bounds

## Reads the pose already on screen. No texture readback or extra actor advance.
func displayed_body_bounds() -> Rect2:
	if _cooked != null:
		return _sprite_bounds(_cooked_sprites,true)
	var composite: Rect2 = sprite_world_bounds(_composite_nodes.get("body") as Sprite2D)
	if composite.has_area(): return composite
	return _sprite_bounds(_layers,true)

## True when the applied pose has at least one shown layer with a texture and
## a non-empty, non-transparent region, independent of whether this preview is
## inside a visible tree yet (boss body audit; no texture readback).
func has_drawable_pose() -> bool:
	var sprites: Array = []
	if _cooked != null: sprites.append_array(_cooked_sprites)
	else:
		sprites.append_array(_layers)
		sprites.append_array(_composite_nodes.values())
	for value: Variant in sprites:
		var sprite: Sprite2D = value as Sprite2D
		if not is_instance_valid(sprite) or not sprite.visible or sprite.texture == null or sprite.modulate.a <= 0.0: continue
		if sprite.get_rect().has_area(): return true
	return false

## Apply the authored art's first visible offset once, then let its own
## animation move normally. Blank lead-in frames leave the anchor pending.
func _align_combat_caption() -> void:
	var bounds: Rect2 = _sprite_bounds(_cooked_sprites) if _cooked != null else _sprite_bounds(_layers + _effect_nodes.values() + _composite_nodes.values())
	if not bounds.has_area(): return
	global_position += _caption_anchor - Vector2(bounds.get_center().x,bounds.end.y)
	_caption_anchor = Vector2.INF

func _load_reference_overlay_bindings(selection: Dictionary) -> void:
	_reference_overlay_parents.clear()
	var path: String = str(selection.get("overlay_whitelist_path",""))
	if path.is_empty(): return
	var expected: String = str(selection.get("overlay_whitelist_sha256",""))
	if not REFERENCE_BANK.valid_sha(expected) or not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != expected:
		reference_bank_status["overlay_status"] = "normal_visual_whitelist_missing_or_changed"
		return
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Dictionary or value.get("schema") != 1 or value.get("source_snapshot") != "patch523" or not value.get("parents") is Dictionary:
		reference_bank_status["overlay_status"] = "normal_visual_whitelist_invalid"
		return
	_reference_overlay_parents = value.parents.duplicate(true)
	reference_bank_status["overlay_status"] = "explicit_normal_visual_source_token_whitelist"

func _dispatch_reference_overlays(frames: Array, track: Dictionary, total: float, direction: int) -> void:
	if _playback_mode != "compatible" or _reference_overlay_parents.is_empty() or _is_overlay: return
	var parent_key: String = "%d:%d" % [int(track.get("source_sprite_id",_record.source_sprite_id)),int(track.source_action_id)]
	var allowed: Variant = _reference_overlay_parents.get(parent_key,{})
	if not allowed is Dictionary or allowed.is_empty(): return
	var clock_key: String = _role + (":" + str(_sequence) if _role == "attack" else "")
	if clock_key != _reference_overlay_key:
		_reference_overlay_key = clock_key
		_reference_overlay_clock = -0.000000001
	var end: float = _clock if bool(track.loop) else minf(_clock,total)
	if end < _reference_overlay_clock: _reference_overlay_clock = -0.000000001
	var first_cycle: int = maxi(0,int(floor(maxf(0.0,_reference_overlay_clock)/total))) if bool(track.loop) else 0
	var last_cycle: int = int(floor(end/total)) if bool(track.loop) else 0
	var target_pattern: RegEx = _overlay_target_pattern()
	for cycle: int in range(first_cycle,last_cycle+1):
		var boundary: float = float(cycle)*total
		for token_index: int in range(frames.size()):
			if boundary > _reference_overlay_clock and boundary <= end:
				var bindings: Variant = allowed.get(str(token_index),[])
				if bindings is Array:
					for binding: Variant in bindings:
						if not binding is Dictionary or binding.get("classification") != "normal_visual" or binding.get("source_action_key") != track.source_action_key or not REFERENCE_BANK.integer(binding.get("target_sprite_id"),1) or not REFERENCE_BANK.integer(binding.get("child_action_id")): continue
						var literal_target: bool = false
						for annotation: Dictionary in track.get("source_annotations",[]):
							if int(annotation.get("token_index",-1)) != token_index: continue
							for match_value: RegExMatch in target_pattern.search_all(str(annotation.get("raw",""))):
								if int(match_value.get_string(1)) == int(binding.target_sprite_id): literal_target = true
						if literal_target: _spawn_reference_overlay(binding,track,token_index,direction)
			boundary += preload("res://scripts/animation/source_presentation_policy.gd").duration(frames[token_index])
	_reference_overlay_clock = end

func _spawn_reference_overlay(binding: Dictionary, parent_track: Dictionary, token_index: int, stored_direction: int) -> bool:
	# Existing ]SpriteID host compatibility: one supplied action, snapshotted anchor
	# and stored facing, one shot. No native signal, sound, damage or nested dispatch.
	var overlay = get_script().new()
	overlay.cell_origin = cell_origin
	overlay.playback_mode_override = _playback_mode
	var parent: Node = get_parent() if get_parent() != null else self
	parent.add_child(overlay)
	# The source event copies position/direction; the scene parent owns lifetime.
	overlay.set_as_top_level(true)
	TwilightWorldRenderScale.follow_world(overlay)
	if not overlay._configure_reference_bank(_manifest_path,str(_reference_card_context.manifest_sha256),int(binding.target_sprite_id),{"idle":int(binding.child_action_id)},{"idle":false},"idle","overlay"):
		overlay.free()
		return false
	overlay._reference_texture_budget = _reference_texture_budget
	if binding.has("child_source_action_key") and overlay._playback_tracks.idle.get("source_action_key","") != binding.child_source_action_key:
		overlay.free()
		return false
	var source_parent_actor: int = int(parent_track.get("source_sprite_id",_record.source_sprite_id))
	var ancestors: Array = [int(_record.source_sprite_id)]
	if not source_parent_actor in ancestors: ancestors.append(source_parent_actor)
	overlay._reference_overlay_parent = {"request_key":_reference_card_context.request_key,"consumer":_reference_card_context.get("consumer",""),"manifest_sha256":_reference_card_context.manifest_sha256,"ancestor_actor_ids":ancestors,"source_actor_id":source_parent_actor,"source_action_id":parent_track.source_action_id,"source_action_key":parent_track.source_action_key,"source_token_index":token_index,"host_policy":"existing_bracket_sprite_single_action_visual_only"}
	overlay._is_overlay = true
	overlay._overlay_facing = stored_direction
	overlay.global_position = global_position
	overlay.z_index = 2
	_prune_source_overlays()
	_overlay_nodes.append(overlay)
	overlay.advance_reference_source(0.0,"idle",stored_direction)
	return true

func _dispatch_annotations(frames: Array, track: Dictionary, total: float, direction: int) -> void:
	var key: String = _role + (":" + str(_sequence) if _role == "attack" else "")
	if key != _annotation_track_key:
		_annotation_track_key = key
		_annotation_clock = -0.000000001
	var end: float = _clock if bool(track.loop) else minf(_clock, total)
	if end < _annotation_clock: _annotation_clock = -0.000000001
	var first_cycle: int = maxi(0, int(floor(maxf(0.0, _annotation_clock) / total))) if bool(track.loop) else 0
	var last_cycle: int = int(floor(end / total)) if bool(track.loop) else 0
	for cycle: int in range(first_cycle, last_cycle + 1):
		var boundary: float = float(cycle) * total
		for token_index: int in range(frames.size()):
			var frame: Dictionary = frames[token_index]
			if boundary > _annotation_clock and boundary <= end:
				for annotation: Dictionary in frame.get("source_annotations", []):
					native_annotations.emit({"role":_role,"token_index":token_index,"source_group":frame.source_group,"source_frame":frame.source_frame,"source_time":boundary,"direction":direction,"annotation":annotation,"playback_mode":_playback_mode})
			boundary += preload("res://scripts/animation/source_presentation_policy.gd").duration(frame)
	_annotation_clock = end

func _on_source_annotation(event: Dictionary) -> void:
	if _playback_mode != "compatible" or _is_overlay: return
	var regex: RegEx = _overlay_target_pattern()
	for match_value: RegExMatch in regex.search_all(str(event.annotation.get("raw", ""))):
		var target_id: int = int(match_value.get_string(1))
		if REFERENCE_EXCLUSIONS.event_excluded(reference_exclusion_status, event, target_id): continue
		spawn_source_overlay(target_id, posmod(int(event.direction) - 3, 8))

func spawn_source_overlay(sprite_id: int, facing: int, world_point: Vector2 = Vector2.INF) -> bool:
	if current523_source_only_presentation():
		source_effect_status = {"ok":false,"status":"source_only_pending","reason":"current523_typed_effect_reference_required","legacy_media_fallback_allowed":false}
		return false
	var ancestor: Node = self
	while ancestor!=null:
		if ancestor.has_method("presentation_effect_manifest"):
			var path: String = str(ancestor.call("presentation_effect_manifest",sprite_id))
			if not path.is_empty() and FileAccess.file_exists(path):
				var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
				if index is Dictionary and index.get("records") is Dictionary:
					var old_path: String = _manifest_path
					var old_records: Dictionary = _manifest_records
					var old_mode: String = _playback_mode
					_manifest_path = path
					_manifest_records = index.get("records",{})
					_playback_mode = "compatible" # Explicit per-effect opt-in; actor mode is restored.
					var shown: bool = _spawn_source_overlay(sprite_id,facing,world_point)
					_manifest_path = old_path
					_manifest_records = old_records
					_playback_mode = old_mode
					if shown: return true
			break
		ancestor = ancestor.get_parent()
	return _spawn_source_overlay(sprite_id,facing,world_point)

func _spawn_source_overlay(sprite_id: int, facing: int, world_point: Vector2 = Vector2.INF) -> bool:
	if _playback_mode != "compatible" or not _manifest_records.has("overlay:" + str(sprite_id)): return false
	var selected_id: int = sprite_id
	var ancestor: Node = self
	while ancestor != null:
		if ancestor.has_method("select_source_presentation_effect"):
			selected_id = int(ancestor.call("select_source_presentation_effect",sprite_id,_manifest_records))
			break
		ancestor = ancestor.get_parent()
	if selected_id != sprite_id and not _overlay_files_available(selected_id,sprite_id): selected_id = sprite_id
	var overlay = get_script().new()
	overlay.cell_origin = cell_origin
	overlay.playback_mode_override = _playback_mode
	var parent: Node = get_parent() if get_parent() != null else self
	parent.add_child(overlay)
	overlay.global_position = global_position if not world_point.is_finite() else world_point
	if not overlay.configure("overlay:" + str(selected_id), _manifest_path):
		if selected_id == sprite_id or not overlay.configure("overlay:" + str(sprite_id), _manifest_path):
			overlay.free()
			return false
		selected_id = sprite_id
	overlay.set_meta("requested_source_effect",sprite_id)
	overlay.set_meta("selected_source_effect",selected_id)
	overlay._overlay_facing = facing
	overlay.z_index = 2
	_prune_source_overlays()
	_overlay_nodes.append(overlay)
	overlay.advance_source(0.0, "idle", facing, 0, false)
	return true

func _overlay_record(sprite_id: int) -> Dictionary:
	var candidate: Variant = _manifest_records.get("overlay:" + str(sprite_id),{})
	if not candidate is Dictionary or candidate.is_empty(): return {}
	if candidate.has("manifest"):
		var relative: String = str(candidate.manifest)
		if not INSTALL.safe_relative(relative): return {}
		var path: String = INSTALL.resolve_file(_manifest_path.get_base_dir(),relative)
		var file := FileAccess.open(path,FileAccess.READ)
		if file == null or file.get_length()>8*1024*1024: return {}
		file.close()
		candidate = JSON.parse_string(FileAccess.get_file_as_string(path))
	return candidate if candidate is Dictionary else {}

func _overlay_files_available(sprite_id: int, original_id: int = -1) -> bool:
	var candidate: Variant = _overlay_record(sprite_id)
	if not candidate is Dictionary: return false
	var identity: Variant = candidate.get("source_sprite_id")
	if not (identity is int or identity is float) or float(identity)!=float(sprite_id): return false
	if not candidate.get("one_shot_overlay") is bool or candidate.get("one_shot_overlay") != true: return false
	var missing: Variant = candidate.get("source_missing_attachments",[])
	if not (missing is Array or missing is Dictionary) or not missing.is_empty(): return false
	if bool(candidate.get("card_skill_partial_overlay",false)): return false
	var tracks: Variant = candidate.get("tracks",{})
	if not tracks is Dictionary: return false
	var idle: Variant = tracks.get("idle",{})
	if not idle is Dictionary: return false
	if original_id >= 0:
		var original: Dictionary = _overlay_record(original_id)
		var original_tracks: Variant = original.get("tracks",{})
		if not original_tracks is Dictionary: return false
		var original_idle: Variant = original_tracks.get("idle",{})
		if not original_idle is Dictionary: return false
		var action: int = int(idle.get("source_action_id",-1))
		if action < 0 or action != int(original_idle.get("source_action_id",-2)): return false
	var directions: Variant = idle.get("directions",[])
	if not directions is Array or directions.size()!=8: return false
	for frames: Variant in directions:
		if not frames is Array or frames.is_empty(): return false
		for frame: Variant in frames:
			if not frame is Dictionary: return false
			var layers: Variant = frame.get("layers",[])
			var effects: Variant = frame.get("effect_layers",[])
			if not layers is Array or layers.is_empty() or not effects is Array: return false
			for layer: Variant in layers + effects:
				if not layer is Dictionary: return false
				var relative: String = str(layer.get("path",""))
				if not INSTALL.safe_relative(relative) or not FileAccess.file_exists(INSTALL.resolve_file(_manifest_path.get_base_dir(),relative)): return false
	return true

func notify_source_global_event(event_name: String, facing: int) -> bool:
	source_effect_status.clear()
	# ConstantData identifies the resource. Local apply-event placement and an
	# unspecified clock remain labelled compatibility, never recovered M semantics.
	# A missing body has no resolved playback mode. Let the typed effect load
	# its own pinned bank policy; the effect factory still enforces strict mode.
	if _playback_mode != "compatible" and not current523_source_only_presentation(): return false
	var definition: Dictionary = {}
	if not current523_source_only_presentation() and not _manifest_path.is_empty() and FileAccess.file_exists(_manifest_path):
		var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(_manifest_path))
		if INSTALL.card_manifest_problem(index).is_empty():
			definition = index.get("source_global_effects", {}).get(event_name, {})
			if definition.get("source_table", "") == "ConstantData" and spawn_source_overlay(int(definition.get("sprite_id", 0)), facing): return true
	var context: Dictionary = _reference_request_context.duplicate(true)
	context["current523_card_context"] = _reference_card_context.duplicate(true)
	var selected: Dictionary = CURRENT523_EFFECT.select_global(event_name,definition,context)
	return _spawn_current523_source_effect(selected,Vector2.INF,facing)

func notify_source_spell_event(source_spell_id: int, stage: String, world_point: Vector2, facing: int, manifest_path: String = "") -> bool:
	source_effect_status.clear()
	if current523_source_only_presentation():
		source_effect_status = {"ok":false,"status":"source_only_pending","reason":"current523_complete_spell_row_required","legacy_media_fallback_allowed":false}
		return false
	# Only an explicit base508 spell identity reaches this adapter; no old-ID/name match.
	var path: String = _manifest_path if manifest_path.is_empty() else manifest_path
	if path.is_empty() or not FileAccess.file_exists(path): return false
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not INSTALL.card_manifest_problem(index).is_empty(): return false
	var row: Dictionary = index.get("source_spell_bindings", {}).get(str(source_spell_id), {})
	if row.is_empty(): return false
	var fields: Dictionary = {"cast":"CasterEffectSpriteID","impact":"EffectExplosionSpriteID","success":"SuccessEffectSpriteID","fail":"FailEffectSpriteID","critical":"CriticalEffectSpriteID","effect":"EffectSpriteID"}
	if not fields.has(stage): return false
	var sprite: int = int(row.get(fields[stage], 0))
	if sprite <= 0: return false
	# An effect request must not replace an installed card's bank, root or clock.
	var previous_path: String = _manifest_path
	var previous_records: Dictionary = _manifest_records
	var previous_root: String = _root
	var previous_mode: String = _playback_mode
	_manifest_path = path
	_manifest_records = index.get("records", {})
	_root = path.get_base_dir()
	_playback_mode = POLICY.mode(_root, playback_mode_override)
	var shown: bool = spawn_source_overlay(sprite, facing, world_point)
	_manifest_path = previous_path
	_manifest_records = previous_records
	_root = previous_root
	_playback_mode = previous_mode
	if shown: return true
	var selected: Dictionary = CURRENT523_EFFECT.select_spell_row(row,stage,"base508",_reference_request_context)
	return _spawn_current523_source_effect(selected,world_point,facing)

func notify_current_source_spell_event(spell: Dictionary, stage: String, world_point: Vector2, facing: int, context: Dictionary = {}) -> bool:
	# The existing spell owner supplies its actual current source row. This API
	# creates presentation only and never admits/casts a spell or applies damage.
	var supplied_context: Dictionary = _reference_request_context.duplicate(true)
	supplied_context.merge(context,true)
	var selected: Dictionary = CURRENT523_EFFECT.kept_spell_row(spell,stage,supplied_context)
	return _spawn_current523_source_effect(selected,world_point,facing)

## Produce presentation for an existing moving combat flight; never create
## that flight or apply an effect at impact. The real flight owns anchoring,
## facing, duration, cancellation and the original hit callback.
func prepare_current_source_spell_flight(spell: Dictionary, facing: int) -> Node2D:
	var selected: Dictionary = CURRENT523_EFFECT.select_spell_row(spell,"effect","patch523",_reference_request_context)
	if not selected.get("ok",false): return null
	selected.loop_policy={"idle":true}
	selected.host_policy="existing_combat_flight_controls_position_lifetime_and_hit"
	return _make_selected_current_source_effect(selected,facing)

## Starts this spell row's effect banks for `stages` loading on worker threads
## (reference_sp2_bank.prefetch): reads/hashes/parses only, admits and shows
## nothing. The later notify_current_source_spell_event() validates as always
## and uses the prepared inputs. Returns how many inputs are being prepared.
func prefetch_current_source_spell_effects(spell: Dictionary, stages: Array, context: Dictionary = {}) -> int:
	if not REFERENCE_BANK.LOADER.enabled: return 0
	var supplied_context: Dictionary = _reference_request_context.duplicate(true)
	supplied_context.merge(context,true)
	var started: int = 0
	for stage: Variant in stages:
		var selected: Dictionary = CURRENT523_EFFECT.select_spell_row(spell,str(stage),"patch523",supplied_context)
		if not bool(selected.get("ok",false)) or not selected.get("role_actions") is Dictionary: continue
		# A cooked effect needs no bank inputs.
		if COOKED_STORE.available() and COOKED_STORE.lookup_inputs(COOKED_STORE.request_inputs(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),selected.role_actions,selected.loop_policy,"overlay",{},playback_mode_override)).is_empty() == false: continue
		started += REFERENCE_BANK.new().prefetch(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),selected.role_actions)
	return started

func notify_current_source_item_consume(original_item: Dictionary, requested_sprite: int, world_point: Vector2, facing: int, context: Dictionary = {}) -> bool:
	# Called only by the existing item's successful use presentation. Resolve the
	# whole original ItemClass row and its typed consume Bonus, never a Sprite ID
	# coincidence or an instruction to use/consume the item.
	var supplied_context: Dictionary = _reference_request_context.duplicate(true)
	supplied_context.merge(context,true)
	var selected: Dictionary = CURRENT523_EFFECT.select_item_consume(original_item,requested_sprite,supplied_context)
	return _spawn_current523_source_effect(selected,world_point,facing)

## For a cosmetic-only consumable, the owner first verifies it can render.
## Reuse ordinary exact item selection and the reference compositor, but do
## not parent this overlay or publish it unless the owner saves the debit.
func prepare_current_source_item_consume(original_item:Dictionary,requested_sprite:int,facing:int) -> Node2D:
	# Never parse/decode the large raw bank on a bag tap. In production these
	# four particles are already shipped in the optional cooked-v2 pack.
	var supplied:Dictionary=CURRENT523_BANK.options(_reference_request_context)
	if not supplied.get("ok",false) or COOKED_STORE.effect_index(str(supplied.options.manifest_sha256)).is_empty():
		source_effect_status={"ok":false,"status":"selection_pending","reason":"current523_item_effect_cooked_index_required"}
		return null
	var selected:Dictionary=CURRENT523_EFFECT.select_item_consume(original_item,requested_sprite,_reference_request_context)
	var overlay:Node2D=_make_selected_current_source_effect_internal(selected,facing,0,true)
	if not is_instance_valid(overlay):return null
	var direction:int=overlay._overlay_facing
	var frames:Array=overlay._playback_tracks.idle.directions[direction]
	# Fireworks begin on an authored blank frame. Validate the first actual
	# drawable frame detached, then rewind; never skip the blank in live play.
	var delta:float=0.0
	for frame:Dictionary in frames:
		if not overlay.advance_reference_source(delta,"idle",direction):break
		for node:Node in overlay.get_children():
			# Both cooked actors and raw reference sprites use actual textured
			# Sprite2D children, while the cooked track has no raw layer array.
			if node is Sprite2D and node.visible and node.texture!=null and overlay.restart_reference_source("idle",0):
				return overlay
		delta=preload("res://scripts/animation/source_presentation_policy.gd").duration(frame)
	source_effect_status["ok"]=false
	source_effect_status["status"]="selection_pending"
	source_effect_status["reason"]="current523_item_effect_drawable_frame_unavailable"
	overlay.free()
	return null

## Adopt the same detached exact effect only after the successful debit.
func publish_prepared_item_consume(overlay:Node2D,world_point:Vector2) -> void:
	var parent:Node=get_parent() if get_parent()!=null else self
	parent.add_child(overlay)
	overlay.set_as_top_level(true)
	TwilightWorldRenderScale.follow_world(overlay)
	overlay.global_position=world_point
	overlay._reference_overlay_parent["placement_policy"]="existing_caller_world_point"
	overlay.advance_reference_source(0.0,"idle",overlay._overlay_facing)
	_prune_source_overlays()
	_overlay_nodes.append(overlay)
	source_effect_status["status"]="configured_existing_source_effect"
	source_effect_status["placement_policy"]="existing_caller_world_point"

func notify_current_source_invoke_effect(original_option: Dictionary, field: String, world_point: Vector2, facing: int, context: Dictionary = {}) -> bool:
	var supplied_context: Dictionary = _reference_request_context.duplicate(true)
	supplied_context.merge(context,true)
	var selected: Dictionary = CURRENT523_EFFECT.kept_invoke_effect(original_option,field,supplied_context)
	return _spawn_current523_source_effect(selected,world_point,facing)

## The sprite another original row names (TeleportEffect, SpecialSprite ...).
func notify_current_source_table_effect(table: String, row: Dictionary, field: String, world_point: Vector2, facing: int, explicit_action: int = -1) -> bool:
	return _spawn_current523_source_effect(CURRENT523_EFFECT.select_table_effect(table,row,field,_reference_request_context,explicit_action),world_point,facing)

## A detached picture of a lasting state: it repeats until its owner frees it.
## The same frames as a one-shot of that row; only the end of a round differs.
func make_looping_table_effect(table: String, row: Dictionary, field: String, explicit_action: int = -1) -> Node2D:
	var view: Node2D = _make_selected_current_source_effect(CURRENT523_EFFECT.select_table_effect(table,row,field,_reference_request_context,explicit_action),0)
	if view == null: return null
	var track: Dictionary = view._playback_tracks.idle.duplicate()
	track["loop"] = true
	view._playback_tracks["idle"] = track
	var key: String = "%d:%d:%d:%s" % [int(view._record.get("source_sprite_id",-1)),int(track.get("source_action_id",-1)),view._overlay_facing,view._cooked != null]
	if not _aura_travels.has(key): _aura_travels[key] = view._aura_travel_of(track.directions,view._overlay_facing)
	view._aura_travel = _aura_travels[key]
	return view

## An aura's walking action carries the step of the walking body: over its 8
## frames the picture travels one cell in its facing. The body it lies on moves
## by itself, so that travel is taken off again. Half the distance between two
## opposite facings, less what it was on the first frame, is the travel, whatever
## the picture does besides; it counts only when it is an original step (AURA_STEPS), so a picture that is drawn anew
## for each facing is left alone. Some auras (세인트 카운터 18188) have a layer that
## stays with the body and one that travels: decided for each layer.
const AURA_STEPS: Array[Vector2] = [Vector2(48,0), Vector2(24,12), Vector2(24,-12), Vector2(0,24)]
const AURA_STEP_ERROR: float = 3.0 # mean over the layers; a layer is cut to its pixels
var _aura_travel: Array = [] # for each frame the travel of each layer
static var _aura_travels: Dictionary = {} # sprite, action, facing -> its travel
func _aura_travel_of(directions: Array, own_facing: int) -> Array:
	var other: int = posmod(own_facing + 4, 8)
	if directions.size() != 8 or directions[own_facing].size() != 8 or directions[other].size() != 8: return []
	var moved: Array = []
	for index: int in 8:
		var here: PackedVector2Array = _aura_places(directions[own_facing][index], index, own_facing)
		var there: PackedVector2Array = _aura_places(directions[other][index], index, other)
		if here.size() != there.size(): return []
		if index > 0 and here.size() != moved[0].size(): return []
		for layer: int in here.size(): here[layer] = (here[layer] - there[layer]) / 2.0
		moved.append(here)
	var best: Array = []
	var least: float = AURA_STEP_ERROR
	for cell: Vector2 in AURA_STEPS:
		for sense: float in [1.0, -1.0]:
			var out: Array = []
			var error: float = 0.0
			var layers: int = 0
			var travels: bool = false
			for index: int in 8:
				var travel: Vector2 = cell * sense * index / 8.0
				var row: PackedVector2Array = []
				for layer: int in moved[index].size():
					var place: Vector2 = moved[index][layer] - moved[0][layer]
					var with_body: bool = place.distance_to(travel) <= place.length()
					row.append(travel if with_body else Vector2.ZERO)
					error += place.distance_to(row[-1])
					layers += 1
					travels = travels or with_body and index == 7
				out.append(row)
			if travels and error / layers < least:
				least = error / layers
				best = out
	return best

## The middle of each layer one frame draws, in source pixels.
func _aura_places(frame: Dictionary, index: int, facing: int) -> PackedVector2Array:
	var out: PackedVector2Array = []
	if _cooked != null:
		var items: PackedInt32Array = _cooked.index.states[COOKED_STORE.state_for(_cooked_entry, "idle", facing, int(frame.get("cooked_index", index)), 0.0, false)]
		for at: int in range(0, items.size(), COOKED_STORE.FORMAT.ITEM_STRIDE):
			var image: int = items[at] * 5
			out.append(Vector2(items[at + 1] + _cooked.index.images[image + 3] / 2.0, items[at + 2] + _cooked.index.images[image + 4] / 2.0))
		return out
	# Built from the raw bank the layers move together: the first one stands for all.
	for layer: Variant in frame.get("layers", []):
		if layer is Dictionary and layer.get("offset") is Array and layer.offset.size() >= 2: return [Vector2(float(layer.offset[0]), float(layer.offset[1]))]
	return out

## True once every page of this cooked picture is a texture, read on worker
## threads a pose at a time. A picture without cooked pages is ready at once.
var _looping_states: PackedInt32Array = []
var _looping_pages: Array = [] # keeps the prepared textures for the picture's life
var _looping_queued: bool = false
func prepare_looping_pages() -> bool:
	if _cooked == null: return true
	if not _looping_queued:
		_looping_queued = true
		var seen: Dictionary = {}
		for state: int in _cooked_entry.tracks.idle.directions[_overlay_facing].seg_state:
			var pages: Array = COOKED_STORE.state_pages(_cooked,state).keys()
			if pages.all(func(page: int) -> bool: return seen.has(page)): continue
			for page: int in pages: seen[page] = true
			_looping_states.append(state)
	while not _looping_states.is_empty():
		var prepared: Dictionary = COOKED_STORE.prepare_state(_cooked,_looping_states[-1])
		if prepared.status == "pending": return false
		_looping_pages.append(prepared.get("textures",{}))
		_looping_states.resize(_looping_states.size() - 1)
	return true

## The sprite of a Bonus whose owner kept only its value (`kind_name` is the
## BonusType: ItemConsumeEffectSpriteID, BuffShieldEffectSpriteID ...).
func notify_current_source_bonus_effect(kind_name: String, sprite: int, world_point: Vector2, facing: int) -> bool:
	return notify_current_source_table_effect("Bonus",CURRENT523_EFFECT.bonus_row(kind_name,sprite,_reference_request_context),"Value",world_point,facing)

## Original SkipDamageMotionSprite hit effect of `body_sprite` (this actor's
## own original body) at `target_point`, or at `attacker_point` when the row
## says DamageEffectNearAttacker. False when the original declares none.
func notify_current_source_damage_effect(body_sprite: int, target_point: Vector2, attacker_point: Vector2, facing: int) -> bool:
	var selected: Dictionary = CURRENT523_EFFECT.select_damage_effect(body_sprite,_reference_request_context)
	if not bool(selected.get("ok",false)):
		source_effect_status = selected.duplicate(true)
		return false
	return _spawn_current523_source_effect(selected,attacker_point if bool(selected.get("near_attacker",false)) else target_point,facing)

func notify_current_source_weapon_critical(weapon_type: int, point: Vector2, facing: int) -> bool:
	var selected: Dictionary = CURRENT523_EFFECT.kept_weapon_critical(weapon_type,_reference_request_context)
	return _spawn_current523_source_effect(selected,point,facing)

## Android: prepares one critical effect (a select_weapon_critical or
## select_combat_result selection) outside combat. When the cooked pack (with
## or without the r6 feedback sidecar) has its track nothing is built. Else
## its original frames are built once from the installed raw 523 bank and
## every frame is stepped, so a later critical draws it without a cold load.
## Returns "cooked", "raw" (now drawable), "raw_in_play" (desktop: always
## drawable) or the reason it cannot be drawn.
func warm_current523_critical(selected: Dictionary) -> String:
	if not bool(selected.get("ok",false)): return str(selected.get("reason","current523_critical_selection_failed"))
	if str(selected.get("consumer","")) not in CURRENT523_EFFECT.RAW_WARM_CONSUMERS: return "current523_critical_consumer_required"
	if CURRENT523_EFFECT.raw_effects_in_play: return "raw_in_play"
	var sprite: int = int(selected.get("sprite_id",-1))
	if CURRENT523_EFFECT.raw_warmed_sprites.has(sprite): return "raw"
	var status_before: Dictionary = source_effect_status
	var cooked: Variant = _make_selected_current_source_effect_internal(selected,0,0,true)
	if cooked != null:
		cooked.free()
		source_effect_status = status_before
		return "cooked"
	CURRENT523_EFFECT.raw_warmed_sprites[sprite] = true
	var built: Variant = _make_selected_current_source_effect_internal(selected,0,0,false)
	var reason: String = str(source_effect_status.get("reason","current523_source_effect_unavailable"))
	source_effect_status = status_before
	if built == null:
		CURRENT523_EFFECT.raw_warmed_sprites.erase(sprite)
		return reason
	# Step every stored direction's frames once (decode now, not mid-fight).
	var ok: bool = true
	add_child(built)
	built.hide()
	for facing: int in range(8):
		if not built.advance_reference_source(0.0,"idle",facing):
			ok = false
			break
		var total: float = built.role_direction_seconds("idle",facing)
		var clock: float = 0.0
		while clock < total:
			clock += 1.0 / 24.0
			built.advance_reference_source(1.0 / 24.0,"idle",facing)
	built.free()
	if not ok:
		CURRENT523_EFFECT.raw_warmed_sprites.erase(sprite)
		return "current523_source_effect_frame_unavailable"
	return "raw"

func notify_current_source_combat_result(result: String, point: Vector2, align_above: bool = false) -> bool:
	var selected: Dictionary = CURRENT523_EFFECT.select_combat_result(result,_reference_request_context)
	return _spawn_current523_source_effect(selected,point,0,false,align_above)

func clear_current523_combat_feedback() -> void:
	for index: int in range(_overlay_nodes.size() - 1, -1, -1):
		var overlay: Variant = _overlay_nodes[index]
		if not is_instance_valid(overlay):
			_overlay_nodes.remove_at(index)
			continue
		if overlay._reference_overlay_parent.get("consumer") not in COMBAT_FEEDBACK_CONSUMERS: continue
		overlay.hide()
		overlay.queue_free()
		_overlay_nodes.remove_at(index)

func notify_current_source_death_pose(world_point: Vector2, facing: int) -> bool:
	# Keep this detached from the live player's motion/physics lifecycle. The
	# existing death event owns when the copied original pose is requested.
	var request_key: String = str(_reference_card_context.get("request_key",source_selection_status.get("request_key","")))
	var selected: Dictionary = CURRENT523_EFFECT.select_player_death(request_key,_reference_request_context)
	return _spawn_current523_source_effect(selected,world_point,facing,true)

func make_current_source_spell_effect(spell: Dictionary, stage: String, facing: int, context: Dictionary = {}, shared_texture_budget: Dictionary = {}) -> Node2D:
	# The existing owner adopts/positions/advances the returned node. This factory
	# does not parent it, render its first frame or create a gameplay trigger.
	var supplied_context: Dictionary = _reference_request_context.duplicate(true)
	supplied_context.merge(context,true)
	var selected: Dictionary = CURRENT523_EFFECT.select_spell_row(spell,stage,"patch523",supplied_context)
	_reference_texture_budget = shared_texture_budget
	return _make_selected_current_source_effect(selected,facing)

## A one-shot spread over several pages asks a worker for its next pages while
## the present ones play; read when first shown, one page of a boss spell held
## the frame for up to 14 ms on a PC. A page that is not ready in time is still
## read where it was before. An effect of more than LARGE_EFFECT_BYTES also lets
## go of each page it has passed.
const PAGES_AHEAD: int = 2
const LARGE_EFFECT_BYTES: int = 24 * 1024 * 1024
var _page_plan: Dictionary = {} # COOKED_STORE.facing_plan
var _ahead_shown: int = 0
var _ahead_held: Dictionary = {} # page -> its texture until its step is over

func _plan_pages_ahead() -> void:
	_page_plan = COOKED_STORE.kept_facing_plan(_cooked,_cooked_entry,_overlay_facing,PAGES_AHEAD)

## What this effect can hold at once: all its pages, or of a large one the
## pages between the passed and the ones read ahead.
func _planned_bytes() -> int:
	return int(_page_plan.bytes if _page_plan.bytes <= LARGE_EFFECT_BYTES else _page_plan.held)

func _read_pages_ahead(state: int) -> void:
	var at: int = _page_plan.states.find(state,_ahead_shown)
	if at > _ahead_shown:
		for step: int in range(_ahead_shown,at):
			for page: int in _page_plan.opened[step]: _ahead_held.erase(page)
			if _page_plan.bytes > LARGE_EFFECT_BYTES:
				for page: int in _page_plan.passed[step+1]: COOKED_STORE.release_page(_cooked,page)
		_ahead_shown = at
	for step: int in range(_ahead_shown+1,mini(_ahead_shown+1+PAGES_AHEAD,_page_plan.states.size())):
		for page: int in _page_plan.opened[step]:
			if _ahead_held.has(page): continue
			var texture: Texture2D = COOKED_STORE.effect_page_ahead(_cooked,page)
			if texture != null: _ahead_held[page] = texture

func _spawn_current523_source_effect(selected: Dictionary, world_point: Vector2, facing: int, fixed_world_point: bool = false, align_above: bool = false) -> bool:
	var overlay: Variant = _make_selected_current_source_effect(selected,facing)
	if overlay == null: return false
	var parent: Node = get_parent() if get_parent() != null else self
	parent.add_child(overlay)
	# Existing spell/item/invoke callers supply a world-space event snapshot.
	# Only apply events without a point remain attached to their moving owner.
	var world_anchored: bool = fixed_world_point or world_point.is_finite()
	if world_anchored:
		overlay.set_as_top_level(true)
		TwilightWorldRenderScale.follow_world(overlay)
	overlay.global_position = global_position if not world_point.is_finite() else world_point
	var placement: String = "existing_caller_world_point" if world_anchored else "existing_owner_relative_apply_event"
	overlay._reference_overlay_parent["placement_policy"] = placement
	if not overlay.advance_reference_source(0.0,"idle",overlay._overlay_facing):
		source_effect_status["ok"] = false
		source_effect_status["status"] = "selection_pending"
		source_effect_status["reason"] = str(overlay.reference_bank_status.get("error","current523_source_effect_frame_unavailable"))
		overlay.free()
		return false
	if align_above:
		overlay._caption_anchor = world_point
		overlay._align_combat_caption()
	if overlay._reference_overlay_parent.get("consumer") in CRITICAL_CONSUMERS:
		overlay.z_index = CRITICAL_Z
		# Not counted here: the spawn frame has not been rendered yet, and
		# counting it made every spawned critical "drawn", so the HUD notice
		# for a critical that never reached the screen could not fire (phone
		# 2026-12-08, sixth report). The overlay's next _process counts the
		# frame that was rendered, and only when it lay on screen.
	_prune_source_overlays()
	_overlay_nodes.append(overlay)
	source_effect_status["status"] = "configured_existing_source_effect"
	source_effect_status["placement_policy"] = placement
	return true

func _make_selected_current_source_effect(selected: Dictionary, facing: int, texture_budget_bytes: int = 0) -> Node2D:
	return _make_selected_current_source_effect_internal(selected,facing,texture_budget_bytes,false)

func _make_selected_current_source_effect_internal(selected: Dictionary, facing: int, texture_budget_bytes: int, require_cooked: bool) -> Node2D:
	var kept: bool = selected.is_read_only() # a kept selection's rows are shared
	source_effect_status = selected.duplicate(not kept)
	if not bool(selected.get("ok",false)): return null
	if selected.get("source_snapshot") != "patch523" or selected.get("consumer") not in ["spell_effect","global_effect","item_effect","invoke_effect","death_pose","damage_effect","weapon_critical","combat_result","table_effect"] or not selected.get("source_reference") is Dictionary: return null
	if texture_budget_bytes < 0:
		source_effect_status["ok"] = false
		source_effect_status["status"] = "selection_pending"
		source_effect_status["reason"] = "current523_source_effect_texture_budget_invalid"
		return null
	var overlay = get_script().new()
	overlay.cell_origin = cell_origin
	overlay.playback_mode_override = playback_mode_override
	var configured:bool
	# Without the cooked frames, Android would decode this effect's raw SP2
	# bank in the frame of the cast or hit (see raw_effects_in_play).
	if not require_cooked and not CURRENT523_EFFECT.raw_allowed(selected): require_cooked = true
	if require_cooked:
		configured=overlay._configure_reference_bank_internal(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),selected.role_actions,selected.loop_policy,"idle","overlay",{},true)
	else:
		configured=overlay._configure_reference_bank(str(selected.manifest_path),str(selected.manifest_sha256),int(selected.sprite_id),selected.role_actions,selected.loop_policy,"idle","overlay")
	if not configured:
		source_effect_status["ok"] = false
		source_effect_status["status"] = "selection_pending"
		source_effect_status["reason"] = str(overlay.reference_bank_status.get("error","current523_source_effect_unavailable"))
		overlay.free()
		return null
	if bool(overlay._playback_tracks.idle.get("static_pending_timing",false)):
		source_effect_status["ok"] = false
		source_effect_status["status"] = "selection_pending"
		source_effect_status["reason"] = "strict_source_effect_timing_unresolved"
		overlay.free()
		return null
	var shared_budget: Dictionary = _reference_texture_budget
	if shared_budget.is_empty(): shared_budget = {"limit":texture_budget_bytes,"used":0}
	elif texture_budget_bytes > 0:
		if int(shared_budget.get("used",0)) > texture_budget_bytes:
			source_effect_status["ok"] = false
			source_effect_status["status"] = "selection_pending"
			source_effect_status["reason"] = "current523_shared_texture_budget_already_in_use"
			overlay.free()
			return null
		var current_limit: int = int(shared_budget.get("limit",0))
		if current_limit <= 0 or texture_budget_bytes < current_limit: shared_budget["limit"] = texture_budget_bytes
	overlay._reference_texture_budget = shared_budget
	overlay._overlay_facing = posmod(facing+3,8)
	if overlay._cooked != null: overlay._plan_pages_ahead()
	# Cooked atlas pages bypass the raw frame cache. Reserve what this effect
	# can hold at once, including later pages: one facing of the eight the file
	# has. Charging all eight kept 51 boss spell effects (발라카스 8664: 154 MB
	# in the file, 20 MB for one facing) from ever being drawn.
	if overlay._cooked != null and int(shared_budget.get("limit",0)) > 0:
		var atlas_bytes: int = overlay._planned_bytes()
		if atlas_bytes > int(shared_budget.limit)-int(shared_budget.used)-int(shared_budget.get("reserved",0)):
			source_effect_status["ok"] = false
			source_effect_status["status"] = "selection_pending"
			source_effect_status["reason"] = "source_effect_texture_budget_exhausted"
			overlay.free()
			return null
		shared_budget["used"] = int(shared_budget.used) + atlas_bytes
		overlay._reference_texture_charges["cooked_atlas"] = atlas_bytes
	overlay._reference_request_context = selected.get("source_bank_context",{}).duplicate(true)
	overlay._reference_overlay_parent = {"request_key":selected.request_key,"consumer":selected.consumer,"manifest_sha256":selected.manifest_sha256,"source_snapshot":"patch523","request_source_snapshot":selected.get("request_source_snapshot"),"source_reference":selected.source_reference if kept else selected.source_reference.duplicate(true),"host_policy":selected.host_policy,"ancestor_actor_ids":[]}
	overlay._is_overlay = true
	overlay.source_facing = overlay._overlay_facing
	overlay.z_index = 2
	source_effect_status["texture_budget_limit_bytes"] = int(shared_budget.get("limit",0))
	source_effect_status["status"] = "configured_unparented_source_effect"
	return overlay
