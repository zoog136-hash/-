extends "res://scripts/maps/source_population.gd"
class_name Current523SourcePopulation
## Population for a current523 source field. Regions activate within the
## inherited 40-cell window around the player and far actors return to the
## pool. New actors are spread over frames so entering a dense area on a phone
## does not resolve dozens of source records in one frame.
const SPAWNS_PER_FRAME: int = 2
## Spawn work per frame. A spawn whose setup is a first-time (cold) original
## bank load can take hundreds of ms on a phone; once this frame has spent the
## budget no further spawn starts in it, and after a heavy spawn the next
## HEAVY_REST_FRAMES frames start none, so two cold setups never stack into one
## long frame. Deferred slots retry shortly (no failure backoff): monsters can
## appear later, never fewer.
const FRAME_BUDGET_USEC: int = 8000
## A first-time monster kind builds its original SP2 bank one role (idle,
## walk, attack, ...) per spawn attempt instead of all roles in one frame.
const ROLE_BUILDS_PER_SPAWN: int = 1
## ... and verifies (parses) at most this many new original members of it.
const MEMBER_VERIFIES_PER_SPAWN: int = 2
const SP2_BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const SP2_LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const BOSS_VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const HOTSPOTS = preload("res://scripts/maps/field_hotspots523.gd")
const EFFECT_SELECTION = preload("res://scripts/resources/current523_source_effect_selection.gd")
## Spawn setups prepare cold original banks on worker threads (see
## reference_sp2_bank.background_loading). false = the synchronous path.
static var background_loading: bool = true
const HEAVY_SPAWN_USEC: int = 50000
const HEAVY_REST_FRAMES: int = 2
var _budget_frame: int = -1
var _budget_used: int = 0
var _budget_usec: int = 0
var _rest_until_frame: int = -1
## Slots deferred by the budget (or a bank build continued over attempts)
## retry on following frames, not only on the next 0.4 s population wake.
var _retry: Array[Dictionary] = []
const RETRY_PER_FRAME: int = 4

## Only records resolved from the current523 original may live on a source
## field. A record still resolved through the old base508 actor pack
## (non-empty source_m_asset_manifest_path, no current523 final mark) is held:
## the old pack is never a requirement or a fallback here.
static func current_record(record: Dictionary) -> bool:
	return record.get("source_m_current523_final") == true and str(record.get("source_m_asset_manifest_path", "")).is_empty()

## Only a current record is ever put away (_source_record).
func _known_record(kind: String) -> bool:
	return current_record(records[kind]) if records.has(kind) else _folded.has(kind)

func _spawn_slot(slot: Dictionary) -> void:
	var occupant: Variant = slot.get("monster")
	if is_instance_valid(occupant) and not occupant.dead: return
	var names: Array = slot.region.get("monster_types", [])
	if names.is_empty() or not _known_record(str(names[0])):
		slot.patch523_spawn_hold = "old_pack_record_refused"
		slot.remaining = INF
		return
	if slot.has("background_wait") and SP2_LOADER.pending(slot.background_wait):
		# Its original inputs are still being prepared off the main thread: no
		# setup attempt (and no failure backoff) until they are ready.
		slot.budget_deferred = true
		slot.remaining = maxf(float(slot.get("remaining", 0.0)), 0.05)
		FRAME_HITCH.count("spawn.background_pending")
		_queue_retry(slot)
		return
	if slot.has("first_picture") and not slot.first_picture.step():
		# A boss's first picture is still being parsed off the main thread.
		slot.budget_deferred = true
		slot.remaining = maxf(float(slot.get("remaining", 0.0)), 0.05)
		_queue_retry(slot)
		return
	var frame: int = Engine.get_process_frames()
	if not _budget_open(frame):
		# A frame-budget deferral is not a failed floor search: no backoff.
		slot.budget_deferred = true
		slot.remaining = maxf(float(slot.get("remaining", 0.0)), 0.05)
		_queue_retry(slot)
		return
	_budget_used += 1
	slot.erase("budget_deferred")
	var started: int = Time.get_ticks_usec()
	# Cold original inputs are read/hashed/parsed on worker threads; the slot
	# waits for them instead of doing that work in this frame. Input tasks only
	# (SP2_LOADER.inputs_on()) also run on Android, where the worker role builds
	# stay off (reference_sp2_bank builds the role on the main thread from the
	# prepared inputs, as current523_bank_objects already does there). Phone
	# 523.1290 (aden_world): npc 733/726 spawns spent 1.8 s each in
	# view.roles > sp2.bank_load > sp2.parse 1.5 s on the main thread because
	# this gate required SP2_LOADER.enabled.
	_begin_bank_pace()
	# Under a loading screen nobody sees that frame: the boss stands at once.
	BOSS_VIEW.boss_spawn = str(slot.region.get("mode","normal")) == "boss"
	# It waits once per appearance: after the wait (3 s at most) it stands, with a
	# file that is still missing parsed here as before.
	BOSS_VIEW.first_picture_ahead = BOSS_VIEW.boss_spawn and SP2_BANK.background_loading and not slot.has("first_picture") and not _loading_shown()
	var random: int = world.rng.state if BOSS_VIEW.first_picture_ahead else 0
	super._spawn_slot(slot)
	BOSS_VIEW.boss_spawn = false
	BOSS_VIEW.first_picture_ahead = false
	_end_bank_pace()
	slot.erase("background_wait")
	slot.erase("first_picture")
	if BOSS_VIEW.first_picture != null:
		slot.first_picture = BOSS_VIEW.first_picture
		BOSS_VIEW.first_picture = null
		# This attempt only waits: the next one draws the same place and numbers.
		world.rng.state = random
	_spot_built = is_instance_valid(slot.get("monster")) or slot.has("patch523_spawn_hold")
	# It stands: an entry that an earlier deferral left in the queue is void. It
	# brought a monster beaten within those frames back past its respawn time.
	if is_instance_valid(slot.get("monster")): slot.erase("retry_queued")
	if slot.get("patch523_spawn_hold") == "current523_view_deferred":
		# Not a hold: the next attempt continues the same bank build.
		slot.erase("patch523_spawn_hold")
		slot.budget_deferred = true
		# The refusal left INF (a hold). Kept, it emptied the slot for the rest
		# of the visit once a retry met the build pace and left the queue.
		slot.remaining = 0.05
		FRAME_HITCH.count("spawn.view_deferred")
		if not SP2_BANK.background_wait.is_empty():
			slot.background_wait = SP2_BANK.background_wait.duplicate()
			FRAME_HITCH.count("spawn.background_wait")
			# Only started/awaited worker tasks, no actor was built: give back the
			# build token (_take_build_token caps real ~100 ms builds, not this).
			if str(slot.region.get("mode","normal")) != "boss" and _fill_remaining <= 0.0 and not slot.has("instant_due"):
				_build_tokens = minf(BUILD_BURST, _build_tokens + 1.0)
		_queue_retry(slot)
	var spent: int = Time.get_ticks_usec() - started
	_budget_usec += spent
	if spent >= HEAVY_SPAWN_USEC: _rest_until_frame = frame + HEAVY_REST_FRAMES

## At night a day/night place spawns the night class of its kind. One already
## standing at dusk or dawn stays until it is beaten. Without its original body
## the day class stands on.
var now_override: int = -1
func _night_key(region: Dictionary) -> String:
	var key: String = str(region.get("source_night_key", ""))
	if key.is_empty() or not FORMS.is_night(now_override if now_override >= 0 else int(Time.get_unix_time_from_system())): return ""
	return key if _form_ready(region, key) else ""

func _slot_kinds(slot: Dictionary) -> Array:
	var night_key: String = _night_key(slot.get("region", {})) if not slot.has("form") else ""
	return super._slot_kinds(slot) if night_key.is_empty() else [night_key]

func _entry_kinds(region: Dictionary) -> Array:
	var night_key: String = _night_key(region)
	return super._entry_kinds(region) if night_key.is_empty() else [night_key]

static func _begin_bank_pace() -> void:
	# One cold bank role per attempt (see reference_sp2_bank.role_build_budget).
	SP2_BANK.role_build_budget = ROLE_BUILDS_PER_SPAWN
	SP2_BANK.member_verify_budget = MEMBER_VERIFIES_PER_SPAWN
	SP2_BANK.background_loading = background_loading and SP2_LOADER.inputs_on()
	SP2_BANK.background_wait.clear()

static func _end_bank_pace() -> void:
	SP2_BANK.background_loading = false
	SP2_BANK.role_build_budget = -1
	SP2_BANK.member_verify_budget = -1

func _budget_open(frame: int) -> bool:
	if frame != _budget_frame:
		_budget_frame = frame
		_budget_used = 0
		_budget_usec = 0
	return _budget_used < SPAWNS_PER_FRAME and _budget_usec < FRAME_BUDGET_USEC and frame > _rest_until_frame

## Frames that already carry the player's strike (damage, kill, drops, effects)
## and the one after start no hunting spot spawn. A kill without a strike (a
## skill, damage over time) counts too: its refill used to run in that frame. Bounded: strikes that never
## pause delay one by STRIKE_WAIT_FRAMES at most.
const STRIKE_WAIT_FRAMES: int = 6
var _strike_frame: int = -10
var _strike_waited: int = 0
var _strike_asked: int = -1
var _strike_answer: bool = true

func _note_strike(_sequence: int) -> void:
	_strike_frame = Engine.get_process_frames()

## Asked by both queues; a frame counts as waited once.
func _strike_clear(frame: int) -> bool:
	if frame == _strike_asked: return _strike_answer
	_strike_asked = frame
	_strike_answer = frame > _strike_frame + 1 or _strike_waited >= STRIKE_WAIT_FRAMES
	_strike_waited = 0 if _strike_answer else _strike_waited + 1
	return _strike_answer

## A hunting spot monster is the only spawn of its frame.
func _instant_open() -> bool:
	var frame: int = Engine.get_process_frames()
	return _budget_open(frame) and _budget_used == 0 and _strike_clear(frame)

## Only an attempt that really built or prepared a monster closes the frame: a
## search without a point must not cost the field's other monsters their turn.
func _drain_instant() -> void:
	if _instant_due.is_empty(): return
	var waited: int = _strike_waited
	if not _instant_open(): return
	if _prepare_head_view():
		_budget_used = SPAWNS_PER_FRAME
		# Picture and actor are one refill: strikes hold it back only once.
		_strike_waited = waited
		return
	_spot_built = false
	super._drain_instant()
	_budget_used = SPAWNS_PER_FRAME if _spot_built else 0

var _spot_built: bool = false

func release(monster: CharacterBody2D) -> void:
	var due: int = _instant_due.size()
	super.release(monster)
	if _instant_due.size() == due: return
	_note_strike(0)
	_instant_due[-1].view_inputs = monster.source_view_inputs()

## The body picture of the next refill, built one frame before its actor: about
## half of a refill's time. It is made from what the slot's last monster was
## admitted with; the actor's own admission decides, and takes the picture only
## when it asks for exactly that (take_prepared_view).
var _prepared: Dictionary = {}
var views_ahead: Dictionary = {"built": 0, "used": 0}

## True when this frame was spent on a picture.
func _prepare_head_view() -> bool:
	if world.monsters_root.get_child_count() >= MAX_ACTIVE: return false
	for slot: Dictionary in _instant_due:
		if float(slot.instant_at) > _hunt_clock: continue
		var inputs: Variant = slot.get("view_inputs")
		slot.erase("view_inputs")
		if not inputs is Array or inputs.size() != 2 or not _zone_active(slot.region) or not _spot_in_reach(slot.region): return false
		# One left over by a slot that found no place serves an equal monster.
		if not _prepared.is_empty() and _prepared.admission == inputs[1]: return false
		_drop_prepared()
		var started: int = Time.get_ticks_usec()
		var view := TwilightMonster.CURRENT523_SOURCE_M_VIEW.new()
		_begin_bank_pace()
		var ok: bool = view.configure_admitted(inputs[0], inputs[1])
		_end_bank_pace()
		FRAME_HITCH.detail("spawn.view_ahead", started)
		if ok:
			_prepared = {"admission": inputs[1], "view": view}
			views_ahead.built += 1
		else: view.free()
		# A cold bank is as heavy here as in a spawn; the actor waits as after one,
		# and a deferred build is not tried twice in one frame.
		var spent: int = Time.get_ticks_usec() - started
		_budget_usec += spent
		if spent >= HEAVY_SPAWN_USEC: _rest_until_frame = Engine.get_process_frames() + HEAVY_REST_FRAMES
		return true
	return false

## The picture prepared for exactly this admission (its record included), else null.
func take_prepared_view(admission: Dictionary) -> Node2D:
	if _prepared.is_empty() or _prepared.admission != admission: return null
	var view: Node2D = _prepared.view
	_prepared = {}
	views_ahead.used += 1
	return view

func _drop_prepared() -> void:
	if not _prepared.is_empty(): _prepared.view.free()
	_prepared = {}

## Zones wake 40 cells away, which across the screen is farther than any spawn
## point may be (SPAWN_DISTANCE).
func _spot_in_reach(region: Dictionary) -> bool:
	if field == null or not region.get("source_rect") is Rect2i: return true
	var grid: Variant = (field as OriginalPlayableField).coordinates
	var at: Vector2 = grid.to_source(world.player.global_position)
	var box: Rect2i = region.source_rect
	var nearest := Vector2(clampf(at.x, box.position.x, box.end.x - 1), clampf(at.y, box.position.y, box.end.y - 1))
	return grid.to_world(nearest).distance_to(world.player.global_position) <= SPAWN_DISTANCE

## Inside a listed hunting spot monsters appear in view, so the point keeps a
## distance from the player and is not on another monster of the spot.
const HOTSPOT_POINT_TRIES: int = 12
func _spawn_point(region: Dictionary) -> Vector2:
	if not region.has("hotspot"): return super._spawn_point(region)
	for attempt: int in HOTSPOT_POINT_TRIES:
		var point: Vector2 = super._spawn_point(region)
		if not point.is_finite(): return point
		if point.distance_squared_to(world.player.global_position) < HOTSPOTS.PLAYER_DISTANCE * HOTSPOTS.PLAYER_DISTANCE: continue
		if _hotspot_point_free(region, point): return point
	return Vector2.INF

func _hotspot_point_free(region: Dictionary, point: Vector2) -> bool:
	var spacing: float = float(region.get("min_spacing", 24.0))
	for slot: Dictionary in _wake_list():
		if slot.region.get("hotspot") != region.hotspot or not is_instance_valid(slot.monster) or slot.monster.dead: continue
		if slot.monster.global_position.distance_squared_to(point) < spacing * spacing: return false
	return true

func _queue_retry(slot: Dictionary) -> void:
	if slot.get("retry_queued") == true: return
	slot.retry_queued = true
	# Whichever path deferred it (map entry too), a spot slot never spends the
	# respawn tokens of the ordinary monsters.
	if slot.region.has("hotspot"): slot.instant_due = true
	_retry.append(slot)

func configure(controller: Node, value: PlayableField) -> void:
	for slot: Dictionary in _retry: slot.erase("retry_queued")
	_retry.clear()
	_drop_prepared()
	super.configure(controller, value)
	var player: Variant = controller.get("player") if value != null and controller != null else null
	if player is TwilightPlayer and not player.attack_strike.is_connected(_note_strike): player.attack_strike.connect(_note_strike)
	# The first effect of the session would otherwise read/hash/parse the whole
	# bank manifest inside a hit (current523_source_effect_selection.prewarm).
	if value != null and background_loading: EFFECT_SELECTION.prewarm()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _drop_prepared()

func _exit_tree() -> void:
	var player: Variant = world.get("player") if is_instance_valid(world) else null
	if player is TwilightPlayer and player.attack_strike.is_connected(_note_strike): player.attack_strike.disconnect(_note_strike)
	# No actor owns pending results. Leaving a field invalidates its admission
	# tickets without waiting for I/O; a subsequent pump reaps finished jobs.
	preload("res://scripts/resources/cooked_actor_store.gd").cancel_prepared_pages()

func _process(delta: float) -> void:
	# Main-thread publication only; independent of the disabled Android SP2
	# worker policy. Also reaps abandoned first-page requests after a slot left.
	preload("res://scripts/resources/cooked_actor_store.gd").pump_prepared_pages()
	preload("res://scripts/resources/cooked_actor_store.gd").pump_ahead_pages()
	super._process(delta)
	if _retry.is_empty(): return
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_drain_retry()
	FRAME_HITCH.add_self("field_population", hitch_started, hitch_nested)

func _drain_retry() -> void:
	if field == null:
		_retry.clear()
		return
	var tried: int = 0
	# Slots waiting for background preparation are passed over (no token, no
	# setup) until their tasks finished; each is looked at once per frame.
	var waiting: Array[Dictionary] = []
	SP2_LOADER.poll()
	while not _retry.is_empty() and tried < RETRY_PER_FRAME and _budget_open(Engine.get_process_frames()):
		var slot: Dictionary = _retry.pop_front()
		if not slot.has("retry_queued"): continue
		if slot.has("background_wait") and SP2_LOADER.pending(slot.background_wait) or slot.has("first_picture") and not slot.first_picture.step():
			waiting.append(slot)
			continue
		# A spot slot keeps its own rule here too: alone in its frame.
		if slot.has("instant_due") and _zone_active(slot.region) and not _instant_open():
			waiting.append(slot)
			continue
		slot.erase("background_wait")
		slot.erase("retry_queued")
		var occupant: Variant = slot.get("monster")
		if (is_instance_valid(occupant) and not occupant.dead) or slot.has("patch523_spawn_hold") or not _zone_active(slot.region):
			# The player left while a boss's first picture was read: let it go.
			slot.erase("first_picture")
			continue
		# Retries (budget deferrals and the one-role-per-attempt original bank
		# build) are spawn attempts too, so they share the steady respawn pace
		# after the first fill: on the phone they bypassed it and ran ~5 setups
		# a second at ~85 ms each (2026-11-16 523.530: field_population
		# 437 ms of CPU per second). Bosses are never paced.
		if str(slot.region.get("mode","normal"))!="boss" and not slot.has("instant_due") and not _take_spawn_token():
			# It keeps its place; a spot or boss slot behind it needs no token.
			slot.retry_queued = true
			waiting.append(slot)
			continue
		tried += 1
		_spawn_slot(slot)
		if is_instance_valid(slot.get("monster")):
			if slot.has("instant_due"): _budget_used = SPAWNS_PER_FRAME
			slot.erase("budget_deferred")
			slot.erase("instant_due")
			slot.spawn_failures = 0
	# Waiting slots keep their place at the front of the queue.
	if not waiting.is_empty():
		waiting.append_array(_retry)
		_retry = waiting

func _spawn_retry_delay(slot: Dictionary) -> float:
	if slot.has("budget_deferred"):
		slot.erase("budget_deferred")
		return 0.2
	return super._spawn_retry_delay(slot)

## Summary of what the current field asked for and what the roster accepted.
func source_metrics() -> Dictionary:
	var result: Dictionary = {"regions": 0, "registered": 0, "slots": slots.size(), "alive": 0, "held": {}}
	if field == null: return result
	for region: Dictionary in field.data.get("monster_spawn", []):
		result.regions += 1
		if _known_record(str(region.get("source_m_key", ""))): result.registered += 1
	for slot: Dictionary in slots:
		if is_instance_valid(slot.monster) and not slot.monster.dead: result.alive += 1
		if slot.has("patch523_spawn_hold"):
			var reason: String = str(slot.patch523_spawn_hold)
			result.held[reason] = int(result.held.get(reason, 0)) + 1
	return result
