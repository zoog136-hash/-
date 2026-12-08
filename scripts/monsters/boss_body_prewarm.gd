extends RefCounted
## Boss bodies prepared before the boss appears.
##
## A boss appearing in play built its body in the spawn frame: the phone
## recorded sp2.bank_load 247 ms (and sp2.parse) in the frame a boss came out
## (build 523.1238). The field population now asks for each boss region's
## body while its map is entered under the loading screen (and, outside a
## loading screen, a little per frame), through the exact runtime selection
## and loaders, so the spawn finds it ready:
##   - cooked actor pack installed and this body cooked: the cooked index is
##     loaded and the first idle pose's pages are read (cooked_actor_store.gd);
##     a small bounded hold keeps them until the boss uses them.
##   - otherwise the original bank is built (reference_sp2_bank.gd
##     load_shared_bank via original_source_preview.gd, every original check
##     unchanged); its prepared snapshot (reference_sp2_prepared_bank.gd) and
##     the device parse cache serve the boss spawn.
## Nothing here admits, places, spawns or changes a boss clock: the request is
## current523_source_bank_selection.cook_selection(), the same visual
## selection the cook tool and select() resolve for the sprite, and a later
## spawn still runs its own admission and selection.
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## In play: at most this many new original roles / members per step, the
## same budget a current523 spawn attempt uses.
const STEP_ROLE_BUILDS: int = 1
const STEP_MEMBER_VERIFIES: int = 2
## In-play steps a body may take before it is left to the spawn itself.
const MAX_STEPS: int = 48
const RESULTS_MAX: int = 64
const HOLD_MAX: int = 6

## body key -> "cooked" | "bank" | "failed:<reason>"
static var results: Dictionary = {}
static var _steps: Dictionary = {}
## body key -> {actor, textures}: cooked first poses kept for the boss.
static var _held: Dictionary = {}
static var counters: Dictionary = {}

static func reset_for_tests() -> void:
	results.clear()
	_steps.clear()
	_held.clear()
	counters.clear()

static func _count(name: String) -> void:
	counters[name] = int(counters.get(name, 0)) + 1

static func body_key(selected: Dictionary) -> String:
	return var_to_str([str(selected.get("manifest_sha256", "")), int(selected.get("sprite_id", -1)), STORE.root()])

static func _remember(key: String, state: String) -> String:
	results.erase(key)
	while results.size() >= RESULTS_MAX: results.erase(results.keys()[0])
	results[key] = state
	_steps.erase(key)
	return state

static func held_count() -> int:
	return _held.size()

## One preparation step for `sprite_id`. `in_play` false (under a loading
## screen): the whole body now. true: one bounded step; returns "deferred"
## while more steps are needed. `context` is the boss record the spawn uses
## (its current523_source_bank options, if any).
static func warm(sprite_id: int, context: Dictionary, in_play: bool) -> String:
	if not BANK.integer(sprite_id, 0): return "no_sprite"
	var selected: Dictionary = SELECTION.cook_selection(sprite_id, context)
	if not selected.get("ok", false): return "selection_unavailable"
	return warm_selected(selected, in_play)

## warm() for an already resolved NPC visual selection.
static func warm_selected(selected: Dictionary, in_play: bool) -> String:
	var key: String = body_key(selected)
	if results.has(key):
		_count("known")
		return str(results[key])
	var started: int = FRAME_HITCH.now()
	if STORE.available():
		var cooked: Dictionary = STORE.lookup(selected)
		if not cooked.is_empty():
			if in_play and _hold_prepared(key, cooked) == "pending":
				# Worker reads of the first pose are still running: ask again
				# on a later step, never waiting in this frame.
				var waited: int = int(_steps.get(key, 0)) + 1
				_steps[key] = waited
				FRAME_HITCH.detail("boss.prewarm_cooked", started)
				if waited <= MAX_STEPS:
					_count("cooked_pending")
					return "deferred"
				_count("cooked_step_limit")
				_hold(key, cooked, false)
			elif not in_play:
				_hold(key, cooked, true)
			FRAME_HITCH.detail("boss.prewarm_cooked", started)
			_count("cooked")
			return _remember(key, "cooked")
	if in_play and not LOADER.enabled:
		# Without worker preparation (Android) an original step in play costs
		# the same frame time the spawn's own budgeted attempt would: left to
		# the spawn (or to the next map entry under its loading screen).
		_count("left_to_spawn")
		return "left_to_spawn"
	var steps: int = int(_steps.get(key, 0)) + 1
	if in_play and steps > MAX_STEPS:
		_count("step_limit")
		return _remember(key, "failed:step_limit")
	_steps[key] = steps
	var saved: Array = [BANK.role_build_budget, BANK.member_verify_budget, BANK.background_loading]
	if in_play:
		BANK.role_build_budget = STEP_ROLE_BUILDS
		BANK.member_verify_budget = STEP_MEMBER_VERIFIES
		BANK.background_loading = LOADER.enabled
		BANK.background_wait.clear()
	var preview := PREVIEW.new()
	preview.cached_frames = true
	var configured: bool = preview._configure_selected_roles(selected, "idle")
	var error: String = str(preview.reference_bank_status.get("error", ""))
	preview.free()
	BANK.role_build_budget = saved[0]
	BANK.member_verify_budget = saved[1]
	BANK.background_loading = saved[2]
	FRAME_HITCH.detail("boss.prewarm_bank", started)
	if configured:
		_count("bank")
		return _remember(key, "bank")
	if error == BANK.ROLE_DEFERRED:
		_count("deferred")
		return "deferred"
	_count("failed")
	return _remember(key, "failed:" + error)

## In play: the first idle pose's pages through the store's worker
## preparation (cooked_actor_store.prepare_state: worker read and decode, one
## upload per frame), so a boss appearing outside a loading screen no longer
## reads and decodes them synchronously in its spawn frame (phone report:
## "보스등장시 지연 발생"). "pending" while reads run; "held" once the pose
## is ready, or held without pages where the store keeps the synchronous path
## (no idle track, oversized pose), exactly as before.
static func _hold_prepared(key: String, cooked: Dictionary) -> String:
	var entry: Dictionary = cooked.entry
	if not entry.get("runtime_tracks", {}).has("idle"):
		_hold(key, cooked, false)
		return "held"
	var state: int = STORE.initial_state(entry, "idle", posmod(2 + 3, 8))
	var prepared: Dictionary = STORE.prepare_state(cooked.actor, state) if state >= 0 else {"status":"unsupported"}
	match str(prepared.get("status", "")):
		"pending":
			return "pending"
		"ready":
			_held.erase(key)
			while _held.size() >= HOLD_MAX: _held.erase(_held.keys()[0])
			_held[key] = {"actor":cooked.actor, "textures":(prepared.textures as Dictionary).values()}
			_count("cooked_prepared")
			return "held"
	_hold(key, cooked, false)
	return "held"

## Keeps the cooked index and, under loading, the first idle pose's page
## textures (the view's initial role/direction) for the boss spawn.
static func _hold(key: String, cooked: Dictionary, read_pages: bool) -> void:
	var textures: Array = []
	var entry: Dictionary = cooked.entry
	if read_pages and entry.get("runtime_tracks", {}).has("idle"):
		var state: int = STORE.initial_state(entry, "idle", posmod(2 + 3, 8))
		if state >= 0:
			for page: int in STORE.state_pages(cooked.actor, state):
				var texture: Texture2D = STORE.page_texture(cooked.actor, page)
				if texture != null: textures.append(texture)
	_held.erase(key)
	while _held.size() >= HOLD_MAX: _held.erase(_held.keys()[0])
	_held[key] = {"actor":cooked.actor, "textures":textures}
