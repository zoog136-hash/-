extends RefCounted
## Runtime reader of the installed cooked actor pack (cooked_actor_format.gd).
##
## The pack's ZIP parts were verified by SHA-256 against the pins in
## scripts/boot/cooked_actor_pins.gd when they were installed
## (source523_pack.gd). Actor files are read here without per-draw or
## per-advance byte checks: integrity is install-time (docs/RESOURCE_INTEGRITY_POLICY.md,
## "변환 시 1회 검증 + 변환물 SHA 고정"). A file that is missing, malformed, of
## another FORMAT, or cooked from another selection (bank manifest, roles,
## playback mode, copy-free path) is never used: the caller falls back to the
## original runtime path for that actor.
##
## Loaded actors (index + GPU textures) are kept in a bounded LRU by texture
## bytes. Evicting only drops this store's reference; actors on screen keep
## their textures alive until they are freed.
const FRAME_HITCH_PATH: String = "res://scripts/boot/frame_hitch_log.gd"
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const POLICY = preload("res://scripts/animation/source_playback_policy.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const INSTALL_ROOT := "user://source523"
const STATE := "user://source523/cooked_actors.json"
const SETTINGS := "user://twilight_cooked_actors.cfg"
const DEFAULT_BUDGET_BYTES: int = 96 * 1024 * 1024
const MISSING_MAX: int = 4096
const PAGE_RETRY_MSEC: int = 250

## One bundle file: shared pages/images/states and its entries (one per
## cooked selection/request of this body, e.g. every weapon family).
class CookedActor:
	extends RefCounted
	var key: String = ""
	var path: String = ""
	var data_start: int = 0
	var index: Dictionary = {}
	## Page textures, null until a state that draws from the page is shown.
	var textures: Array = []
	## Weak refs to immutable pages that may still have an on-screen owner
	## after reserve eviction. Their lifetime is not extended by this table.
	var live_textures: Dictionary[int,WeakRef] = {}
	## Retry transient reads per bundle page, shared by actors using the bundle.
	var page_retry_after: Dictionary[int,int] = {}
	## entry key (var_to_str of its inputs) -> entry; each entry also holds
	## "runtime_tracks" shaped for the existing view API (duration/timing).
	var entries: Dictionary = {}
	var bytes: int = 0
	## legacy_multiply_scope(): -1 unknown, 0 off, 1 clothes/effect items, 2 also body items.
	var legacy_multiply: int = -1
	## Unpacked bytes of all its pages (-1 unknown).
	var raw_bytes: int = -1
	## Pages read ahead for it, and those of them read again soon after they left.
	var ahead_read: int = 0
	var ahead_again: int = 0
	## -1 while reading ahead is stopped for it (own reads so far: ahead_own).
	var ahead_state: int = 0
	## The last facing plans, [entry, direction, ahead, plan] (kept_facing_plan).
	var plans: Array = []
	var ahead_own: int = 0

static var budget_bytes: int = DEFAULT_BUDGET_BYTES
## Tests and desktop: a cooked directory (the folder holding FORMAT_TAG).
static var root_override: String = ""
## Tests and the cook tool: never use a cooked actor (original path only).
static var disabled: bool = false
static var _root: String = ""
static var _root_known: bool = false
static var _cache: Dictionary = {} # absolute path -> CookedActor, oldest first
# Index LRU eviction doesn't destroy an actor still owned by a view or page.
# Remember these actors weakly so the next lookup can reuse both its index and
# live page textures without enlarging the strong index reserve.
static var _live_actors: Dictionary[String,WeakRef] = {}
static var _new_actor_loads: int = 0
static var _bytes: int = 0
static var _missing: Dictionary = {}
static var _feedback_root: String = ""
static var _feedback_paths: Dictionary[String,String] = {}
static var _counters: Dictionary = {}

static func _count(name: String, amount: int = 1) -> void:
	_counters[name] = int(_counters.get(name, 0)) + amount

static func reset_for_tests() -> void:
	finish_prepared_pages()
	finish_warm_pages()
	finish_ahead_pages()
	_cache.clear()
	_live_actors.clear()
	_new_actor_loads = 0
	_missing.clear()
	_feedback_root = ""
	_feedback_paths.clear()
	_counters.clear()
	_required_reported.clear()
	last_miss = ""
	_bytes = 0
	_root = ""
	_root_known = false
	_effect_index = {}
	_effect_index_root = "-"
	_stop_compacting()
	_pages.clear()
	_page_bytes = 0
	budget_bytes = DEFAULT_BUDGET_BYTES

static func stats() -> Dictionary:
	return {"format":FORMAT.FORMAT,"root":root(),"entries":_cache.size(),"bytes":_page_bytes,"pages":_pages.size(),"index_bytes":_bytes,"budget_bytes":budget_bytes,"missing":_missing.size(),"counters":_counters.duplicate(),
		"pinned_pages":_pinned.size(),"warm_queue":_warm_queue.size(),"warm_jobs":_warm_jobs.size()}

## Phone game pack (2026-12-09 decision: the phone plays from a game pack
## that carries the cooked actors and only the original SP2 the cooked pack
## does not cover). On the phone the cooked pack is mandatory: the setting
## cannot turn it off, and a request whose cooked bundle exists but holds no
## entry for these exact inputs is reported (required_miss) and refused
## instead of silently drawing from the original bank, whose members the game
## pack no longer carries for cooked sprites. A sprite without any cooked
## bundle keeps the original path. Desktop/CI keep the previous behaviour.
static var phone_required: bool = OS.has_feature("android")
## Why the last lookup_inputs() returned {}: "", "absent" (no bundle file:
## the sprite is not cooked), "broken" (the bundle does not read),
## "entry_absent" (bundle without these inputs), "off" (no cooked root).
static var last_miss: String = ""
## Receives each distinct required miss; push_error reaches the phone's error
## record (scripts/boot/error_record.gd). Tests substitute a collector.
static var required_miss_reporter: Callable = func(message: String) -> void: push_error(message)
static var _required_reported: Dictionary = {}

## True when the request just looked up must not fall back to the original
## raw bank (phone game pack, the sprite's bundle lacks these inputs).
static func raw_fallback_refused() -> bool:
	return phone_required and last_miss in ["entry_absent", "broken"]

static func _required_miss(inputs: Dictionary, reason: String) -> void:
	_count("required_miss")
	var key: String = "%s:%s:%d" % [reason, str(inputs.get("consumer", "")), int(inputs.get("sprite_id", -1))]
	if _required_reported.has(key) or _required_reported.size() >= MISSING_MAX: return
	_required_reported[key] = inputs.duplicate(true)
	required_miss_reporter.call("cooked actor entry missing (phone game pack, no original fallback): " + key)

## True when the installed cooked pack holds an entry for exactly these
## inputs. A quiet probe (no counters, no required-miss report): a caller that
## tries several candidate selections in order (town NPC idle actions) asks
## first so the phone game pack never reports a candidate the sprite lacks.
static func has_entry(inputs: Dictionary) -> bool:
	if not cookable_consumer(str(inputs.get("consumer", ""))): return false
	var folder: String = root()
	if folder.is_empty(): return false
	var path: String = folder.path_join(file_for(inputs))
	var actor: Variant = _cache.get(path)
	if not actor is CookedActor:
		var live: WeakRef = _live_actors.get(path)
		actor = live.get_ref() if live != null else null
	if not actor is CookedActor:
		if _missing.has(path): return false
		var loaded: Dictionary = load_actor(path)
		if not loaded.ok:
			while _missing.size() >= MISSING_MAX: _missing.erase(_missing.keys()[0])
			_missing[path] = loaded.error
			return false
		actor = loaded.actor
		_live_actors[path] = weakref(actor)
	var entry: Variant = actor.entries.get(entry_key(inputs))
	return entry is Dictionary and entry.get("inputs") == inputs

## Each distinct required miss of this process: "reason:consumer:sprite" ->
## the requested inputs (bounded; tools/pack/usage_scenarios.gd compares them
## with the bundle's entries).
static func required_misses() -> Dictionary:
	return _required_reported.duplicate(true)

## The user setting (default on). Off: every actor uses the original path.
## Always on with the phone game pack (phone_required).
static func setting_enabled() -> bool:
	if phone_required: return true
	var config := ConfigFile.new()
	if config.load(SETTINGS) != OK: return true
	return bool(config.get_value("cooked", "enabled", true))

static func set_setting_enabled(value: bool) -> Error:
	cancel_prepared_pages()
	var config := ConfigFile.new()
	config.load(SETTINGS)
	config.set_value("cooked", "enabled", value)
	_root_known = false
	return config.save(SETTINGS)

## The installed state written by the installer once every pinned part was
## verified and extracted, or {}.
static func installed_state() -> Dictionary:
	if not FileAccess.file_exists(STATE) or FileAccess.get_size(STATE) > 64 * 1024: return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATE))
	if not value is Dictionary or value.get("format") != FORMAT.FORMAT or value.get("cooked_id") != PINS.cooked_id or str(PINS.cooked_id).is_empty() or value.get("complete") != true: return {}
	return value

## Absolute folder of FORMAT_TAG's actor files, or "" when the cooked pack is
## not installed, is another build's pack, or is turned off.
static func root() -> String:
	if disabled: return ""
	if _root_known: return _root
	_root_known = true
	_root = ""
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if "--twilight-cooked-actors-off" in arguments or OS.get_environment("TWILIGHT_COOKED_ACTORS") == "0": return _root
	var requested: String = root_override
	for argument: String in arguments:
		if argument.begins_with("--twilight-cooked-actors="): requested = argument.trim_prefix("--twilight-cooked-actors=")
	if not requested.is_empty():
		if DirAccess.dir_exists_absolute(requested.path_join(FORMAT.FORMAT_TAG)): _root = requested.path_join(FORMAT.FORMAT_TAG)
		return _root
	if not setting_enabled() or installed_state().is_empty(): return _root
	_root = ProjectSettings.globalize_path(INSTALL_ROOT.path_join(PINS.COOKED_DIR).path_join(FORMAT.FORMAT_TAG))
	return _root

static func available() -> bool:
	return not root().is_empty()

static func _ints(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if value is Dictionary:
		for key: Variant in value: out[str(key)] = int(value[key]) if value[key] is int or value[key] is float else value[key]
	return out

static func _bools(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if value is Dictionary:
		for key: Variant in value: out[str(key)] = bool(value[key]) if value[key] is bool else value[key]
	return out

## Playback mode original_source_preview.gd resolves for this request.
static func request_mode(manifest_path: String, consumer: String, override: String = "") -> String:
	if consumer.is_empty(): return override if override in ["strict", "compatible"] else "strict"
	return POLICY.mode(manifest_path.get_base_dir(), override)

## A card/NPC/class selection as given to _configure_selected_roles (before
## its optional roles are resolved): the fields that decide what is drawn.
static func selection_inputs(selected: Dictionary, override: String = "") -> Dictionary:
	var consumer: String = str(selected.get("consumer", ""))
	return {"kind":"selection","consumer":consumer,"sprite_id":int(selected.get("sprite_id", -1)),
		"role_actions":_ints(selected.get("role_actions", {})),"loop_policy":_bools(selected.get("loop_policy", {})),
		"optional_role_actions":_ints(selected.get("optional_role_actions", {})),"optional_role_actor_ids":_ints(selected.get("optional_role_actor_ids", {})),
		"optional_role_loop_policy":_bools(selected.get("optional_role_loop_policy", {})),"role_actor_ids":_ints(selected.get("role_actor_ids", {})),
		"manifest_sha256":str(selected.get("manifest_sha256", "")).to_lower(),
		"mode":request_mode(str(selected.get("manifest_path", "")), consumer, override),"screen_copy":COMPOSITOR.screen_copy_available}

## A direct _configure_reference_bank request (effects, ammo, overlays).
static func request_inputs(manifest_path: String, manifest_sha: String, sprite: int, bindings: Dictionary, loops: Dictionary, consumer: String, role_actor_ids: Dictionary, override: String = "") -> Dictionary:
	return {"kind":"request","consumer":consumer,"sprite_id":sprite,"role_actions":_ints(bindings),"loop_policy":_bools(loops),
		"role_actor_ids":_ints(role_actor_ids),"manifest_sha256":manifest_sha.to_lower(),
		"mode":request_mode(manifest_path, consumer, override),"screen_copy":COMPOSITOR.screen_copy_available}

## Requests that are never cooked: an independent source layer is drawn with
## its parent's draw flags, so it is part of its parent's cooked frames.
static func cookable_consumer(consumer: String) -> bool:
	return consumer != "source_layer"

## NPC bodies the game pack ships with their town pose alone (npc_49.twca: the
## golem of 과거의 말하는 섬 only stood in a town before). An add-on may add a
## file but never replaces one of the pack, so their fighting poses have their
## own: npc_49_field.twca.
const FIELD_FILES: Array[int] = [49]

## The bundle file of a consumer's body sprite (all its cooked entries).
static func file_for(inputs: Dictionary) -> String:
	var sprite: int = int(inputs.get("sprite_id", -1))
	var field: bool = sprite in FIELD_FILES and inputs.get("consumer") == "npc" and (inputs.get("role_actions", {}) as Dictionary).has("attack")
	# The actions only a summoned creature uses (summon_body523.gd): the one
	# NPC request without a standing pose, in a file of its own for the same reason.
	var cast: bool = inputs.get("consumer") == "npc" and not (inputs.get("role_actions", {"idle":0}) as Dictionary).has("idle")
	return "actors/%s_%d%s.twca" % [str(inputs.get("consumer", "")).replace(":", "_"), sprite, "_field" if field else ("_cast" if cast else "")]

static func entry_key(inputs: Dictionary) -> String:
	return var_to_str(inputs)

## Back-compatible NPC selection lookup.
static func lookup(selected: Dictionary, override: String = "") -> Dictionary:
	return lookup_inputs(selection_inputs(selected, override))

## Published by the optional sidecar after its ZIP and member checks. Keep
## the original actor directory and effect index independent of the sidecar.
static func admit_feedback_overlays(folder: String, supplement: String, names: Array) -> void:
	_feedback_root = folder
	_feedback_paths.clear()
	for name: String in names:
		var relative: String = "actors/" + name
		if FileAccess.file_exists(folder.path_join(relative)): continue
		var path: String = supplement.path_join(name)
		_feedback_paths[relative] = path
		_missing.erase(path)

## {actor, entry} cooked from exactly these inputs, or {} (original path).
## `report` false: the caller tries another entry of the same file and reports
## itself (report_miss) when there is none.
static func lookup_inputs(inputs: Dictionary, report: bool = true) -> Dictionary:
	last_miss = ""
	if not cookable_consumer(str(inputs.get("consumer", ""))): return {}
	var folder: String = root()
	if folder.is_empty():
		last_miss = "off"
		if phone_required: _required_miss(inputs, "cooked_pack_not_installed")
		return {}
	var relative: String = file_for(inputs)
	var path: String = folder.path_join(relative)
	if folder == _feedback_root and inputs.get("consumer") == "overlay" and inputs.get("manifest_sha256") == PINS.SOURCE_BANK_MANIFEST_SHA256:
		path = _feedback_paths.get(relative,path)
	var actor: Variant = _cache.get(path)
	if actor is CookedActor:
		_cache.erase(path)
		_cache[path] = actor
		_count("hit")
	else:
		var live: WeakRef = _live_actors.get(path)
		actor = live.get_ref() if live != null else null
		if actor is CookedActor:
			_count("index_live_reuse")
		else:
			_live_actors.erase(path)
			if _missing.has(path):
				_count("missing_memo")
				last_miss = "absent" if str(_missing[path]) == "absent" else "broken"
				return {}
			var loaded: Dictionary = load_actor(path)
			if not loaded.ok:
				while _missing.size() >= MISSING_MAX: _missing.erase(_missing.keys()[0])
				_missing[path] = loaded.error
				_count("miss:" + str(loaded.error))
				# A bundle that exists but does not read is broken, not absent.
				last_miss = "absent" if str(loaded.error) == "absent" else "broken"
				if phone_required and last_miss == "broken": _required_miss(inputs, "bundle_" + str(loaded.error))
				return {}
			actor = loaded.actor
			_live_actors[path] = weakref(actor)
			_new_actor_loads += 1
			if _new_actor_loads % 64 == 0:
				for stale_path: String in _live_actors.keys():
					if _live_actors[stale_path].get_ref() == null: _live_actors.erase(stale_path)
			_count("loaded")
		_cache[path] = actor
		_bytes += actor.bytes
		_trim()
	var entry: Variant = actor.entries.get(entry_key(inputs))
	if not entry is Dictionary or entry.get("inputs") != inputs:
		_count("entry_absent")
		last_miss = "entry_absent"
		if report: report_miss(inputs)
		return {}
	return {"actor":actor,"entry":entry}

static func report_miss(inputs: Dictionary) -> void:
	if phone_required and last_miss == "entry_absent": _required_miss(inputs, "entry_absent")

const INDEX_CACHE_MAX: int = 192
## Loaded page textures, oldest first: "file#page" -> [actor, page, bytes].
static var _pages: Dictionary = {}
static var _page_bytes: int = 0

static func _trim() -> void:
	while _cache.size() > INDEX_CACHE_MAX:
		var oldest: String = _cache.keys()[0]
		_bytes -= int(_cache[oldest].bytes)
		_cache.erase(oldest)
		_count("index_evicted")

## The texture of one page, loaded on first use. Pages past the byte budget
## are dropped oldest first (a sprite showing one keeps it alive).
static func cached_page_texture(actor: CookedActor, page: int) -> Texture2D:
	var key: String = actor.path + "#" + str(page)
	var texture: Variant = actor.textures[page]
	if texture is Texture2D:
		if _pages.has(key):
			var known: Array = _pages[key]
			_pages.erase(key)
			_pages[key] = known
		return texture
	var known_live: WeakRef = actor.live_textures.get(page)
	if known_live != null:
		var still_live: Variant = known_live.get_ref()
		if still_live is Texture2D:
			# Do not promote: an actor already owns the page and another
			# reserve entry should not be displaced by its visible layers.
			_count("page_live_reuse")
			return still_live
		actor.live_textures.erase(page)
	return null

static func page_texture(actor: CookedActor, page: int) -> Texture2D:
	var cached: Texture2D = cached_page_texture(actor, page)
	if cached != null:
		if not _ahead_unseen.is_empty(): _ahead_unseen.erase(actor.path + "#" + str(page))
		return cached
	if actor.ahead_read > 0:
		_count("page_ahead_late")
		if actor.ahead_state < 0:
			actor.ahead_own += 1
			if actor.ahead_own >= AHEAD_RESUME_READS: actor.ahead_state = 1
	var job: Variant = null
	if not _page_jobs.is_empty() and _prepare_root == root():
		job = _page_jobs.get(var_to_str(_page_input(actor, page)))
		if job != null and job.cancelled: job = null
	if job != null:
		var prepared: Texture2D = job.get("texture")
		if prepared != null:
			_install_page_texture(actor, page, prepared, int(job.input[4]))
			actor.page_retry_after.erase(page)
			_count("page_demand_reuse_texture")
			return prepared
	if actor.page_retry_after.get(page, 0) > Time.get_ticks_msec(): return null
	var image: Image = null
	if job != null and _collect_prepared_job(job):
		image = job.result[0]
	# A visible pose must draw immediately. Only a completed CPU result
	# may replace the normal synchronous read; never wait on active I/O.
	if image == null: image = _take_warm_image(actor, page)
	if image == null: image = _take_ahead_image(actor, page)
	if image == null:
		_count("page_demand_read")
		# Named for the phone record: a synchronous read + Zstd decode on the
		# main thread (523.1255: player.visual 47-78 ms frames with no stage).
		# Loaded here, not preloaded: this store sits on the memory-pressure
		# preload chain, where the extra script raised the static peak the
		# definition stream test measures (19.4 -> 22.1 MB, limit 21.6 MB).
		var hitch: GDScript = load(FRAME_HITCH_PATH)
		var read_started: int = hitch.now()
		var file := FileAccess.open(actor.path, FileAccess.READ)
		if file != null: image = FORMAT.read_page(file, actor.index.pages[page], actor.data_start)
		hitch.detail("cooked.page_demand_read", read_started)
	else:
		_count("page_demand_reuse_image")
	if image == null:
		_count("page_unreadable")
		actor.page_retry_after[page] = Time.get_ticks_msec() + PAGE_RETRY_MSEC
		return null
	actor.page_retry_after.erase(page)
	var made: ImageTexture = _upload(image)
	_install_page_texture(actor, page, made, image.get_data_size())
	# Admission and playback converge on the same GPU object, even if the
	# worker was still busy when the demand read started.
	if job != null:
		job.texture = made
		job.erase("failed")
		if not job.has("task"): job.result[0] = null
	return made

## The copy to the GPU, named apart from the read and the decode.
static func _upload(image: Image) -> ImageTexture:
	var hitch: GDScript = load(FRAME_HITCH_PATH)
	var started: int = hitch.now()
	var made: ImageTexture = ImageTexture.create_from_image(image)
	hitch.detail("cooked.page_upload", started)
	return made

static func _install_page_texture(actor: CookedActor, page: int, made: Texture2D, bytes: int) -> void:
	var key: String = actor.path + "#" + str(page)
	# Direct tooling callers can load the same bundle outside the runtime index
	# cache. If they replace a reserved key, release its old accounting first.
	if _pages.has(key): _demote_page(key)
	actor.textures[page] = made
	actor.live_textures[page] = weakref(made)
	_pages[key] = [actor, page, bytes]
	_page_bytes += bytes
	_count("page_loaded")
	trim_to_budget()

## Releases the oldest loaded pages until the page bytes fit budget_bytes
## (the newest page stays, as before). Actors on screen keep their textures.
static func trim_to_budget() -> void:
	if _page_bytes <= budget_bytes: return
	if _pinned.is_empty():
		while _page_bytes > budget_bytes and _pages.size() > 1:
			_demote_page(_pages.keys()[0])
			_count("page_evicted")
		return
	# Pinned pages (warm_entry) stay; the oldest unpinned pages go first.
	var keys: Array = _pages.keys()
	var last: String = keys[-1]
	for key: String in keys:
		if _page_bytes <= budget_bytes: return
		if key == last or _pinned.has(key): continue
		_demote_page(key)
		_count("page_evicted")

static func _demote_page(key: String) -> void:
	var entry: Array = _pages[key]
	_pages.erase(key)
	_page_bytes -= int(entry[2])
	entry[0].textures[int(entry[1])] = null
	if entry[0].ahead_read > 0: _ahead_left[key] = Time.get_ticks_msec()
	if _ahead_unseen.erase(key):
		_count("page_ahead_dropped")

## --- Warm (pinned) actor pages ---------------------------------------------
## The player's own body is drawn every frame and turns, walks and attacks in
## all 8 directions. Each pose's pages were read, Zstd-decoded and uploaded on
## the main thread the first time it was shown, and again after monster pages
## pushed them out of the shared reserve (phone 523.1255 hunting session:
## player.visual frames of 47-78 ms, recurring late in the run). warm_entry()
## reads one entry's pages on worker threads ahead of use, uploads at most
## WARM_UPLOADS_PER_FRAME per frame, and keeps them out of reserve eviction.
## Bounded by WARM_RAW_BYTES (roles in WARM_ROLE_ORDER first); one warm entry
## at a time, so a new request releases the previous pins. Pixels are the
## same FORMAT.read_page() result a synchronous read would produce.
const WARM_RAW_BYTES: int = 24 * 1024 * 1024
const WARM_MAX_JOBS: int = 2
const WARM_UPLOADS_PER_FRAME: int = 1
const WARM_ROLE_ORDER: Array[String] = ["idle", "walk", "run", "attack", "hit"]
static var _pinned: Dictionary = {} # "path#page" -> true
static var _warm_request: String = ""
static var _warm_queue: Array = [] # [actor, page] still to read, in priority order
static var _warm_jobs: Dictionary = {} # "path#page" -> {actor, page, result, task}
static var _warm_frame: int = -1
static var _warm_uploads: int = 0

## Every page `entry` can draw, role by role (WARM_ROLE_ORDER first), as
## [page, raw bytes] pairs without repeats.
static func entry_pages(actor: CookedActor, entry: Dictionary) -> Array:
	var roles: Array[String] = []
	for role: String in WARM_ROLE_ORDER:
		if entry.tracks.has(role): roles.append(role)
	for role: Variant in entry.tracks:
		if not str(role) in roles: roles.append(str(role))
	var seen: Dictionary = {}
	var out: Array = []
	for role: String in roles:
		for direction: Dictionary in entry.tracks[role].directions:
			var states: Array = Array(direction.seg_state)
			if int(direction.get("end_state", -1)) >= 0: states.append(int(direction.end_state))
			for state: int in states:
				if state < 0 or state >= actor.index.states.size(): continue
				for page: int in state_pages(actor, state):
					if seen.has(page): continue
					seen[page] = true
					out.append([page, int(actor.index.pages[page].raw)])
	return out

## How a one-shot `idle` track of `entry` goes through its pages in one stored
## facing. A step begins with each state that needs a page not shown before.
## {states: first state of each step, opened: pages each step needs first, passed: pages never needed again from
## that step on, bytes: all its pages, held: the most held at once when `ahead`
## further steps are read early and passed pages are let go}
static func facing_plan(actor: CookedActor, entry: Dictionary, direction: int, ahead: int) -> Dictionary:
	var own: Dictionary = entry.tracks.idle.directions[direction]
	var states: PackedInt32Array = []
	var first: Dictionary = {}
	var last: Dictionary = {}
	var seen: Dictionary = {}
	for state: int in Array(own.seg_state) + [int(own.get("end_state", -1))]:
		if state < 0 or state >= actor.index.states.size(): continue
		var pages: Array = seen.get_or_add(state, state_pages(actor, state).keys())
		if states.is_empty() or not first.has_all(pages): states.append(state)
		for page: int in pages:
			first.get_or_add(page, states.size() - 1)
			last[page] = states.size() - 1
	var opened: Array = []
	var passed: Array = []
	for step: int in states.size():
		opened.append([])
		passed.append([])
	var bytes: int = 0
	var held: PackedInt64Array = []
	held.resize(states.size())
	for page: int in first:
		var raw: int = int(actor.index.pages[page].raw)
		bytes += raw
		opened[first[page]].append(page)
		if last[page] + 1 < states.size(): passed[last[page] + 1].append(page)
		for step: int in range(maxi(0, first[page] - ahead), last[page] + 1): held[step] += raw
	var most: int = 0
	for step: int in held: most = maxi(most, step)
	return {"states":states, "opened":opened, "passed":passed, "bytes":bytes, "held":most}

## facing_plan() of an effect shown again and again, read only: it depends on the
## actor's file alone.
const PLANS_KEPT: int = 16
static func kept_facing_plan(actor: CookedActor, entry: Dictionary, direction: int, ahead: int) -> Dictionary:
	for known: Array in actor.plans:
		if known[1] == direction and known[2] == ahead and is_same(known[0], entry): return known[3]
	if actor.plans.size() >= PLANS_KEPT: actor.plans.pop_front()
	actor.plans.append([entry, direction, ahead, facing_plan(actor, entry, direction, ahead)])
	return actor.plans[-1][3]

## The next pages of an effect that is playing. Its own two reads, apart from
## prepare_state(): that queue holds the first poses of monsters coming up, and
## a boss spell must not make them wait.
const EFFECT_READS_MAX: int = 2
const EFFECT_READ_KEPT_MSEC: int = 1000
static var _effect_reads: Dictionary = {} # "path#page" -> {task, result, asked}
static var _effect_upload_frame: int = -1

## Page `page` as a texture once a worker has read it, else null: ask again next
## frame. At most one is uploaded a frame. A page shown before it is ready is
## read by page_texture() as before.
static func effect_page_ahead(actor: CookedActor, page: int) -> Texture2D:
	var texture: Texture2D = cached_page_texture(actor, page)
	var now: int = Time.get_ticks_msec()
	if texture != null or int(actor.page_retry_after.get(page, 0)) > now: return texture
	var key: String = actor.path + "#" + str(page)
	if not _effect_reads.has(key):
		for old: String in _effect_reads.keys(): # an effect that ended while its page was read
			if now - int(_effect_reads[old].asked) > EFFECT_READ_KEPT_MSEC and WorkerThreadPool.is_task_completed(_effect_reads[old].task): _end_effect_read(old)
		if _effect_reads.size() >= EFFECT_READS_MAX: return null
		var result: Array = [null]
		_effect_reads[key] = {"result":result, "asked":now, "task":WorkerThreadPool.add_task(_read_prepared_page.bind(_page_input(actor, page), result), false, "cooked effect page")}
		return null
	_effect_reads[key].asked = now
	if _effect_upload_frame == Engine.get_process_frames() or not WorkerThreadPool.is_task_completed(_effect_reads[key].task): return null
	var image: Image = _end_effect_read(key)
	if image == null:
		_count("page_unreadable")
		actor.page_retry_after[page] = now + PAGE_RETRY_MSEC
		return null
	_effect_upload_frame = Engine.get_process_frames()
	texture = _upload(image)
	_install_page_texture(actor, page, texture, image.get_data_size())
	_count("page_effect_ahead")
	return texture

static func _end_effect_read(key: String) -> Image:
	WorkerThreadPool.wait_for_task_completion(_effect_reads[key].task)
	var image: Image = _effect_reads[key].result[0]
	_effect_reads.erase(key)
	return image

## Lets go of a loaded page that a large effect has passed, so that one boss
## spell does not push the actors' pages out of the shared reserve. Another
## sprite showing it keeps its texture.
static func release_page(actor: CookedActor, page: int) -> void:
	var key: String = actor.path + "#" + str(page)
	if not _pages.has(key) or _pinned.has(key): return
	_demote_page(key)
	_count("page_passed")

## Starts (or keeps) warming `entry` of `actor`. Repeated calls with the same
## actor and entry only pump. Returns the number of pinned pages.
static func warm_entry(actor: CookedActor, entry: Dictionary) -> int:
	if actor == null or entry.is_empty() or not entry.has("tracks"): return 0
	var request: String = actor.path + "|" + entry_key(entry.get("inputs", {}))
	if request != _warm_request:
		release_warm_pages()
		_warm_request = request
		var raw: int = 0
		for pair: Array in entry_pages(actor, entry):
			if raw + int(pair[1]) > WARM_RAW_BYTES:
				_count("page_warm_over_cap")
				continue
			raw += int(pair[1])
			_pinned[actor.path + "#" + str(pair[0])] = true
			if not actor.textures[int(pair[0])] is Texture2D: _warm_queue.append([actor, int(pair[0])])
		_count("page_warm_requests")
	pump_warm_pages()
	return _pinned.size()

## Collects finished reads, uploads at most WARM_UPLOADS_PER_FRAME per engine
## frame and keeps up to WARM_MAX_JOBS worker reads running. Never waits.
static func pump_warm_pages() -> void:
	var frame: int = Engine.get_process_frames()
	if frame != _warm_frame:
		_warm_frame = frame
		_warm_uploads = 0
	for key: String in _warm_jobs.keys():
		var job: Dictionary = _warm_jobs[key]
		if not WorkerThreadPool.is_task_completed(int(job.task)): continue
		if _warm_uploads >= WARM_UPLOADS_PER_FRAME: break
		WorkerThreadPool.wait_for_task_completion(int(job.task))
		_warm_jobs.erase(key)
		var actor: CookedActor = job.actor
		var page: int = int(job.page)
		var image: Image = job.result[0]
		if not _pinned.has(key) or actor.textures[page] is Texture2D: continue
		if image == null:
			_count("page_warm_unreadable")
			continue
		_install_page_texture(actor, page, _upload(image), image.get_data_size())
		_warm_uploads += 1
		_count("page_warm_upload")
	while _warm_jobs.size() < WARM_MAX_JOBS and not _warm_queue.is_empty():
		var next: Array = _warm_queue.pop_front()
		var actor: CookedActor = next[0]
		var page: int = int(next[1])
		var key: String = actor.path + "#" + str(page)
		if actor.textures[page] is Texture2D or _warm_jobs.has(key): continue
		var result: Array = [null]
		var task: int = WorkerThreadPool.add_task(_read_prepared_page.bind(_page_input(actor, page), result), false, "cooked warm page")
		_warm_jobs[key] = {"actor":actor, "page":page, "result":result, "task":task}
		_count("page_warm_submitted")

## A demand read of a page whose warm read already finished uses that image.
static func _take_warm_image(actor: CookedActor, page: int) -> Image:
	var key: String = actor.path + "#" + str(page)
	var job: Variant = _warm_jobs.get(key)
	if job == null or not WorkerThreadPool.is_task_completed(int(job.task)): return null
	WorkerThreadPool.wait_for_task_completion(int(job.task))
	_warm_jobs.erase(key)
	var image: Image = job.result[0]
	if image != null: _count("page_warm_demand_reuse")
	return image

## Drops the pins and the queue. In-flight reads finish on their own and
## their images are discarded at the next pump (never joined here).
static func release_warm_pages() -> void:
	_pinned.clear()
	_warm_queue.clear()
	_warm_request = ""
	for key: String in _warm_jobs.keys():
		if WorkerThreadPool.is_task_completed(int(_warm_jobs[key].task)):
			WorkerThreadPool.wait_for_task_completion(int(_warm_jobs[key].task))
			_warm_jobs.erase(key)
	trim_to_budget()

## Teardown/tests: joins in-flight warm reads.
static func finish_warm_pages() -> void:
	for job: Dictionary in _warm_jobs.values(): WorkerThreadPool.wait_for_task_completion(int(job.task))
	_warm_jobs.clear()
	_warm_queue.clear()
	_pinned.clear()
	_warm_request = ""

## --- Look-ahead for a boss body ------------------------------------------------
## A boss has few but large pages (npc_16313: 361 pages of 3 MB, 1.1 GB in all;
## one attack facing one way draws from four of them). The first frame that
## needed a page read, unpacked and uploaded it on the main thread: 40-250 ms on
## a PC for the first page of an attack, again for every new facing, and again
## once the 96 MB reserve had dropped it. While a boss is shown, the pages it
## will need next are read on a worker instead: the rest of the running motion,
## then attack, hit and walk of its facing, then of the facings beside it.
## Nothing waits for these reads: a page that is needed first is read at once,
## as before. The pages live in the same reserve with the same byte budget.
const AHEAD_RAW_BYTES: int = 48 * 1024 * 1024
const AHEAD_MAX_JOBS: int = 2
## Bosses that asked within this time share AHEAD_RAW_BYTES: each may hold half
## of the reserve alone, not one after another push the others' pages out.
const AHEAD_ACTIVE_MSEC: int = 1000
## A body from this size on is read ahead whoever wears it: many monsters of a
## boss slot are not marked as a boss, and their pages are as large.
const AHEAD_BODY_BYTES: int = 64 * 1024 * 1024
## Drawn pictures read ahead in the running motion, and at the start of the others
## the same facing can change to. One picture draws from one to five pages, in no
## fixed order, so the reads follow the pictures and not the page numbers.
const AHEAD_RUNNING_STATES: int = 5
const AHEAD_OTHER_STATES: int = 3
## A body whose pages just fit the reserve (npc_13424: 38 pages drawn again and
## again, two motions sharing them) loses them to what is read ahead: 50 reads in a
## fight became 391. When most pages read ahead are ones the reserve dropped within
## AHEAD_AGAIN_MSEC, reading ahead stops for that body. If drawing then needs
## AHEAD_RESUME_READS reads of its own after all, the pages do not fit either way:
## it goes on and is not stopped again.
const AHEAD_AGAIN_MSEC: int = 30000
const AHEAD_TRY_PAGES: int = 16
const AHEAD_RESUME_READS: int = 32
static var _ahead_queue: Array = [] # [WeakRef(actor), page], nearest need first
static var _ahead_jobs: Dictionary = {} # "path#page" -> {actor, page, result, task}
static var _ahead_frame: int = -1
static var _ahead_left: Dictionary = {} # "path#page" of a body read ahead -> msec it left the reserve
static var _ahead_unseen: Dictionary = {} # "path#page" read ahead and not drawn yet
static var _ahead_active: Dictionary = {} # bundle path -> msec of its last request
static var _ahead_motion: Dictionary = {} # bundle path -> "role:direction" last asked for

static func large_body(actor: CookedActor) -> bool:
	if actor.raw_bytes < 0:
		actor.raw_bytes = 0
		for page: Dictionary in actor.index.pages: actor.raw_bytes += int(page.raw)
	return actor.raw_bytes >= AHEAD_BODY_BYTES

## Pages of the `count` pictures drawn after `state` in one motion and facing
## (from its start when `state` is -1 or not part of it), nearest first.
static func next_pages(actor: CookedActor, entry: Dictionary, role: String, direction: int, state: int, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not entry.tracks.has(role): return out
	var track: Dictionary = entry.tracks[role]
	var row: Dictionary = track.directions[direction]
	var states: PackedInt32Array = row.seg_state
	if states.is_empty(): return out
	var at: int = states.find(state) if state >= 0 else -1
	for step: int in range(1, mini(count, states.size()) + 1):
		var next: int = at + step
		if next >= states.size():
			if not bool(track.get("loop", false)): break
			next %= states.size()
		if states[next] < 0 or states[next] >= actor.index.states.size(): continue
		for page: int in state_pages(actor, states[next]):
			if not out.has(page): out.append(page)
	return out

## Called when a boss or a large body changed its drawn state (`state` of `role` facing
## `direction`). Replaces what this actor still had queued.
static func look_ahead(actor: CookedActor, entry: Dictionary, role: String, direction: int, state: int) -> void:
	if actor == null or entry.is_empty() or not entry.has("tracks") or actor.ahead_state < 0 or load("res://scripts/boot/memory_pressure.gd").low: return
	var wanted: PackedInt32Array = next_pages(actor, entry, role, direction, state, AHEAD_RUNNING_STATES)
	var motion: String = "%s:%d" % [role, direction]
	if _ahead_motion.get(actor.path) == motion:
		# Further into the same motion: what else it asked for stays queued.
		for item: Array in _ahead_queue:
			if item[0].get_ref() == actor: wanted.append(item[1])
	else:
		_ahead_motion[actor.path] = motion
		if role != "death":
			for other: String in ["attack", "hit", "walk", "run", "idle"]:
				if other != role: wanted.append_array(next_pages(actor, entry, other, direction, -1, AHEAD_OTHER_STATES))
			for turn: int in [1, -1]:
				for other: String in ["walk", "run", "attack"]: wanted.append_array(next_pages(actor, entry, other, posmod(direction + turn, 8), -1, 1))
			wanted.append_array(next_pages(actor, entry, "death", direction, -1, 1))
	request_ahead(actor, wanted)

## Queues pages of `actor` (nearest need first, AHEAD_RAW_BYTES of them) and
## replaces what it still had queued. For bodies and effects that know what
## they draw next.
static func request_ahead(actor: CookedActor, wanted: PackedInt32Array) -> void:
	_ahead_queue = _ahead_queue.filter(func(item: Array) -> bool: return item[0].get_ref() != null and item[0].get_ref() != actor)
	var now: int = Time.get_ticks_msec()
	_ahead_active[actor.path] = now
	for path: String in _ahead_active.keys():
		if now - int(_ahead_active[path]) > AHEAD_ACTIVE_MSEC:
			_ahead_active.erase(path)
			_ahead_motion.erase(path)
	var share: int = AHEAD_RAW_BYTES / _ahead_active.size()
	var raw: int = 0
	var seen: Dictionary = {}
	var queued: Array = []
	for page: int in wanted:
		if seen.has(page): continue
		seen[page] = true
		raw += int(actor.index.pages[page].raw)
		if raw > share: break
		# A page already here moves to the end of the eviction order.
		if cached_page_texture(actor, page) == null: queued.append([weakref(actor), page])
	queued.append_array(_ahead_queue)
	_ahead_queue = queued
	pump_ahead_pages()

## Uploads one finished page per frame and keeps up to AHEAD_MAX_JOBS reads
## running. Never waits.
static func pump_ahead_pages() -> void:
	if _ahead_jobs.is_empty() and _ahead_queue.is_empty(): return
	var frame: int = Engine.get_process_frames()
	if frame != _ahead_frame:
		for key: String in _ahead_jobs.keys():
			var job: Dictionary = _ahead_jobs[key]
			if not WorkerThreadPool.is_task_completed(int(job.task)): continue
			WorkerThreadPool.wait_for_task_completion(int(job.task))
			_ahead_jobs.erase(key)
			var actor: CookedActor = job.actor.get_ref()
			var image: Image = job.result[0]
			if actor == null or image == null or cached_page_texture(actor, int(job.page)) != null: continue
			_install_page_texture(actor, int(job.page), _upload(image), image.get_data_size())
			_ahead_frame = frame
			_ahead_unseen[key] = true
			actor.ahead_read += 1
			if Time.get_ticks_msec() - int(_ahead_left.get(key, -AHEAD_AGAIN_MSEC)) < AHEAD_AGAIN_MSEC:
				actor.ahead_again += 1
				_count("page_ahead_again")
				if actor.ahead_state == 0 and actor.ahead_read >= AHEAD_TRY_PAGES and actor.ahead_again * 2 > actor.ahead_read:
					actor.ahead_state = -1
					_count("ahead_stopped")
					_ahead_queue = _ahead_queue.filter(func(item: Array) -> bool: return item[0].get_ref() != actor)
			_count("page_ahead_upload")
			break
	while _ahead_jobs.size() < AHEAD_MAX_JOBS and not _ahead_queue.is_empty():
		var next: Array = _ahead_queue.pop_front()
		var actor: CookedActor = next[0].get_ref()
		if actor == null: continue
		var page: int = int(next[1])
		var key: String = actor.path + "#" + str(page)
		if _ahead_jobs.has(key) or cached_page_texture(actor, page) != null: continue
		var result: Array = [null]
		var task: int = WorkerThreadPool.add_task(_read_prepared_page.bind(_page_input(actor, page), result), false, "cooked boss page")
		_ahead_jobs[key] = {"actor":next[0], "page":page, "result":result, "task":task}
		_count("page_ahead_submitted")

## A needed page whose look-ahead read already finished uses that image.
static func _take_ahead_image(actor: CookedActor, page: int) -> Image:
	var key: String = actor.path + "#" + str(page)
	var job: Variant = _ahead_jobs.get(key)
	if job == null or not WorkerThreadPool.is_task_completed(int(job.task)): return null
	WorkerThreadPool.wait_for_task_completion(int(job.task))
	_ahead_jobs.erase(key)
	if job.result[0] != null: _count("page_ahead_demand_reuse")
	return job.result[0]

## Teardown/tests: joins in-flight look-ahead reads.
static func finish_ahead_pages() -> void:
	for job: Dictionary in _ahead_jobs.values(): WorkerThreadPool.wait_for_task_completion(int(job.task))
	_ahead_jobs.clear()
	_ahead_queue.clear()
	_ahead_motion.clear()
	_ahead_active.clear()
	_ahead_unseen.clear()
	_ahead_left.clear()

## Gameplay NPC first-pose preparation: only the gameplay NPC view calls this
## before admission. The player, cards, effects and later animation pages keep
## synchronous semantics. On by default since the 523 original-pack field run
## (120 s auto-hunt, PC: spawn 17.4 -> 8.3 ms, view setup 6.4 -> 0.9 ms per
## spawn; phone 523.1260: population.wake 28-35 ms frames in play). Turn off
## with --twilight-cooked-npc-prewarm-off or TWILIGHT_COOKED_NPC_PREWARM=0.
static var npc_page_prewarm: bool = not ("--twilight-cooked-npc-prewarm-off" in OS.get_cmdline_user_args() or OS.get_environment("TWILIGHT_COOKED_NPC_PREWARM") == "0")
const PREPARE_MAX_JOBS: int = 8
const PREPARE_PACKED_BYTES: int = 8 * 1024 * 1024
## Charge twice the unpacked bytes (decompress buffer + Image / upload copy),
## even after a result becomes a held texture. Packed input is charged separately.
const PREPARE_RAW_BYTES: int = 32 * 1024 * 1024
const PREPARE_IDLE_MSEC: int = 2000
const PREPARE_UPLOADS_PER_FRAME: int = 1
static var _page_jobs: Dictionary = {} # immutable page identity -> main-owned job
static var _page_groups: Dictionary = {} # whole pose reservations, shared pages refcounted
static var _prepare_packed: int = 0
static var _prepare_raw: int = 0
static var _prepare_root: String = ""
static var _prepare_frame: int = -1
static var _prepare_uploads: int = 0

static func prepared_page_stats() -> Dictionary:
	return {"jobs":_page_jobs.size(), "groups":_page_groups.size(), "packed_bytes":_prepare_packed, "raw_bytes":_prepare_raw,
		"frame":_prepare_frame, "uploads":_prepare_uploads}

## These scalar inputs are a snapshot of an already accepted cooked index.
## No actor, track, store Dictionary, GPU object or file handle crosses threads.
static func _page_input(actor: CookedActor, page: int) -> Array:
	var row: Dictionary = actor.index.pages[page]
	var input: Array = [actor.path, actor.data_start, int(row.offset), int(row.bytes), int(row.raw), int(row.w), int(row.h), int(row.format)]
	input.make_read_only()
	return input

static func _read_prepared_page(input: Array, result: Array) -> void:
	var file := FileAccess.open(str(input[0]), FileAccess.READ)
	var entry: Dictionary = {"offset":input[2], "bytes":input[3], "raw":input[4], "w":input[5], "h":input[6], "format":input[7]}
	# Same bounds, Zstd size, format and image validation as synchronous reads.
	result[0] = FORMAT.read_page(file, entry, int(input[1])) if file != null else null

static func _forget_prepared(key: String) -> void:
	var job: Dictionary = _page_jobs[key]
	_prepare_packed -= int(job.input[3])
	_prepare_raw -= int(job.input[4]) * 2
	_page_jobs.erase(key)

## Cancel without joining an in-flight worker. Its reservation remains charged
## until it actually finishes; obsolete results can never be published.
static func cancel_prepared_pages() -> void:
	_page_groups.clear()
	for job: Dictionary in _page_jobs.values(): job.cancelled = true
	pump_prepared_pages()

## Explicit teardown/tests may join; normal request/pump/cancel never does.
static func finish_prepared_pages() -> void:
	for key: String in _effect_reads.keys(): _end_effect_read(key)
	for job: Dictionary in _page_jobs.values():
		if job.has("task"): WorkerThreadPool.wait_for_task_completion(int(job.task))
	_page_jobs.clear()
	_page_groups.clear()
	_prepare_packed = 0
	_prepare_raw = 0
	_prepare_root = ""

static func _collect_prepared_job(job: Dictionary) -> bool:
	if not job.has("task"): return true
	var task: int = job.task
	if not WorkerThreadPool.is_task_completed(task): return false
	WorkerThreadPool.wait_for_task_completion(task)
	job.erase("task")
	return true

static func pump_prepared_pages() -> void:
	var folder: String = root()
	if folder != _prepare_root:
		_prepare_root = folder
		_page_groups.clear()
		for job: Dictionary in _page_jobs.values(): job.cancelled = true
	var frame: int = Engine.get_process_frames()
	if _prepare_frame != frame:
		_prepare_frame = frame
		_prepare_uploads = 0
	var now: int = Time.get_ticks_msec()
	for group: String in _page_groups.keys():
		if now - int(_page_groups[group].touched) > PREPARE_IDLE_MSEC: _release_prepared_group(group)
	for key: String in _page_jobs.keys():
		var job: Dictionary = _page_jobs[key]
		if not _collect_prepared_job(job): continue
		if job.cancelled:
			_forget_prepared(key)
			continue
		if job.has("texture"):
			job.result[0] = null
			continue
		if job.has("failed"): continue
		var image: Image = job.result[0]
		if image == null:
			job.failed = true
			continue
		if _prepare_uploads >= PREPARE_UPLOADS_PER_FRAME: continue
		job.texture = _upload(image)
		job.result[0] = null
		_prepare_uploads += 1
		_count("page_prepared_upload")

## The pages one state draws from (page -> true).
static func state_pages(actor: CookedActor, state: int) -> Dictionary:
	var pages: Dictionary = {}
	var items: PackedInt32Array = actor.index.states[state]
	for at: int in range(0, items.size(), FORMAT.ITEM_STRIDE): pages[int(actor.index.images[items[at] * 5])] = true
	return pages

## {status: ready, textures: ...} holds the entire first pose through admission,
## including pages evicted from the reserve while another page was installed.
## pending never starts an actor's animation clock; unsupported uses the existing
## synchronous path (oversized poses must not wait forever on a bounded queue).
static func prepare_state(actor: CookedActor, state: int) -> Dictionary:
	var folder: String = root()
	if folder != _prepare_root:
		cancel_prepared_pages()
		_prepare_root = folder
	if folder.is_empty() or not actor.path.begins_with(folder + "/"): return {"status":"unsupported"}
	var pages: Dictionary = state_pages(actor, state)
	var inputs: Dictionary = {}
	var keys: Array[String] = []
	var packed: int = 0
	var raw: int = 0
	for page: int in pages:
		var input: Array = _page_input(actor, page)
		inputs[page] = input
		keys.append(var_to_str(input))
		packed += int(input[3])
		raw += int(input[4]) * 2
	if pages.size() > PREPARE_MAX_JOBS or packed > PREPARE_PACKED_BYTES or raw > PREPARE_RAW_BYTES:
		_count("page_prepare_sync_oversize")
		return {"status":"unsupported"}
	var group: String = var_to_str(keys)
	var now: int = Time.get_ticks_msec()
	if _page_groups.has(group): _page_groups[group].touched = now
	pump_prepared_pages()
	if not _page_groups.has(group):
		var warm: Dictionary = {}
		var needed: int = 0
		var blocked: bool = false
		packed = 0
		raw = 0
		for page: int in pages:
			var texture: Texture2D = cached_page_texture(actor, page)
			if texture != null: warm[page] = texture
			var input: Array = inputs[page]
			var key: String = var_to_str(input)
			if _page_jobs.has(key):
				if _page_jobs[key].cancelled: blocked = true
			else:
				if texture == null and int(actor.page_retry_after.get(page, 0)) > now: blocked = true
				needed += 1
				packed += int(input[3])
				raw += int(input[4]) * 2
		if warm.size() == pages.size(): return {"status":"ready", "textures":warm}
		if blocked: return {"status":"pending"}
		# Reserve the WHOLE pose atomically, including warm pages. Partial
		# admissions could fill the queue with groups none of which can finish.
		if _page_jobs.size() + needed > PREPARE_MAX_JOBS or _prepare_packed + packed > PREPARE_PACKED_BYTES or _prepare_raw + raw > PREPARE_RAW_BYTES: return {"status":"pending"}
		_page_groups[group] = {"keys":keys, "touched":now}
		for page: int in pages:
			var input: Array = inputs[page]
			var key: String = var_to_str(input)
			if _page_jobs.has(key):
				_page_jobs[key].users += 1
				continue
			var result: Array = [null]
			var job: Dictionary = {"input":input, "result":result, "cancelled":false, "users":1}
			_prepare_packed += int(input[3])
			_prepare_raw += int(input[4]) * 2
			if warm.has(page): job.texture = warm[page]
			else:
				job.task = WorkerThreadPool.add_task(_read_prepared_page.bind(input, result), false, "cooked NPC first page")
				_count("page_prepare_submitted")
			_page_jobs[key] = job
	var held: Dictionary = {}
	for page: int in pages:
		var job: Dictionary = _page_jobs[var_to_str(inputs[page])]
		if job.has("failed"):
			_count("page_unreadable")
			actor.page_retry_after[page] = now + PAGE_RETRY_MSEC
			_release_prepared_group(group)
			pump_prepared_pages()
			return {"status":"pending", "error":"cooked_actor_page"}
		if job.has("texture"): held[page] = job.texture
	if held.size() != pages.size(): return {"status":"pending"}
	for page: int in held:
		if cached_page_texture(actor, page) != held[page]: _install_page_texture(actor, page, held[page], int(inputs[page][4]))
		actor.page_retry_after.erase(page)
	_release_prepared_group(group)
	pump_prepared_pages()
	return {"status":"ready", "textures":held}

## Same zero-clock frame selection as the preview (including zero-duration
## source frames and its recorded boundary epsilon), without advancing it.
static func initial_state(entry: Dictionary, role: String, direction: int) -> int:
	var track: Dictionary = entry.runtime_tracks[role]
	var frames: Array = track.directions[direction]
	var is_static: bool = bool(track.get("static_pending_timing", false))
	var selected: Dictionary = frames[0] if is_static else frames[-1]
	var time: float = 0.0
	var epsilon: float = 0.000000001 if frames[0].has("presentation_duration") else 0.0
	if not is_static:
		for frame: Dictionary in frames:
			var duration: float = float(frame.get("presentation_duration", frame.duration))
			if time + epsilon < duration:
				selected = frame
				break
			time -= duration
	var ended: bool = not is_static and not bool(track.loop) and float(track.direction_totals[direction]) <= 0.0
	return state_for(entry, role, direction, int(selected.cooked_index), time, ended)

static func _release_prepared_group(group: String) -> void:
	for key: String in _page_groups[group]["keys"]:
		_page_jobs[key].users -= 1
		if int(_page_jobs[key].users) == 0: _page_jobs[key].cancelled = true
	_page_groups.erase(group)

## Reads one cooked actor file into textures and runtime tracks.
## Reads a cooked file's index (no pixels; pages load on first use).
static func load_actor(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok":false,"error":"absent"}
	var file := FileAccess.open(path, FileAccess.READ)
	var head: Dictionary = FORMAT.read_index(file)
	if not head.ok: return head
	var index: Dictionary = head.index
	for page: Variant in index.pages:
		if not page is Dictionary or int(page.get("offset", -1)) < 0 or int(head.data_start) + int(page.get("offset", -1)) + int(page.get("bytes", 0)) > file.get_length() or FORMAT.data_size(int(page.get("w", 0)), int(page.get("h", 0)), int(page.get("format", -1))) != int(page.get("raw", -1)):
			return {"ok":false,"error":"cooked_actor_page_entry"}
	file.close()
	var actor := CookedActor.new()
	actor.key = path.get_file().get_basename()
	actor.path = path
	actor.data_start = int(head.data_start)
	actor.index = index
	actor.textures.resize(index.pages.size())
	actor.bytes = int(head.data_start)
	var images: PackedInt32Array = index.images
	if images.size() % 5 != 0: return {"ok":false,"error":"cooked_actor_images"}
	for at: int in range(0, images.size(), 5):
		if images[at] < 0 or images[at] >= actor.textures.size(): return {"ok":false,"error":"cooked_actor_image_page"}
		var size := Vector2(int(index.pages[images[at]].w), int(index.pages[images[at]].h))
		if images[at + 1] < 0 or images[at + 2] < 0 or images[at + 1] + images[at + 3] > size.x or images[at + 2] + images[at + 4] > size.y: return {"ok":false,"error":"cooked_actor_image_rect"}
	var image_count: int = images.size() / 5
	for state: Variant in index.states:
		if not state is PackedInt32Array or state.size() % FORMAT.ITEM_STRIDE != 0: return {"ok":false,"error":"cooked_actor_state"}
		for at: int in range(0, state.size(), FORMAT.ITEM_STRIDE):
			if state[at] < 0 or state[at] >= image_count or state[at + 6] < 0 or state[at + 6] * 4 + 3 >= index.colors.size(): return {"ok":false,"error":"cooked_actor_state_image"}
	for value: Variant in index.entries:
		if not value is Dictionary or not value.get("inputs") is Dictionary or not value.get("tracks") is Dictionary: return {"ok":false,"error":"cooked_actor_entry"}
		var entry: Dictionary = value
		var runtime_tracks: Dictionary = {}
		for role: Variant in entry.tracks:
			var track: Variant = entry.tracks[role]
			if not track is Dictionary or not track.get("directions") is Array or track.directions.size() != 8: return {"ok":false,"error":"cooked_actor_track"}
			var directions: Array = []
			var direction_totals := PackedFloat64Array()
			var direction_durations: Array[PackedFloat64Array] = []
			for direction: Variant in track.directions:
				if not direction is Dictionary or not direction.get("durations") is PackedFloat64Array or direction.durations.is_empty(): return {"ok":false,"error":"cooked_actor_direction"}
				if direction.seg_start.size() != direction.durations.size() + 1 or direction.seg_end.size() != direction.seg_state.size(): return {"ok":false,"error":"cooked_actor_segments"}
				for state: int in direction.seg_state:
					if state < 0 or state >= index.states.size(): return {"ok":false,"error":"cooked_actor_segment_state"}
				if int(direction.get("end_state", -1)) >= index.states.size(): return {"ok":false,"error":"cooked_actor_end_state"}
				var frames: Array = []
				var total: float = 0.0
				var has_presentation_duration: bool = bool(direction.get("eps", false))
				for frame: int in range(direction.durations.size()):
					var duration: float = direction.durations[frame]
					total += duration
					var cooked_frame: Dictionary = {"duration":duration,"source_frame":direction.source_frames[frame],"source_group":direction.source_groups[frame],"cooked_index":frame}
					# The original preview's boundary epsilon depends on this key.
					if has_presentation_duration: cooked_frame["presentation_duration"] = duration
					frames.append(cooked_frame)
				directions.append(frames)
				direction_totals.append(total)
				direction_durations.append(direction.durations)
			runtime_tracks[str(role)] = {"loop":bool(track.loop),"static_pending_timing":bool(track.static_pending_timing),"fps":track.get("fps"),"effective_fps":track.get("effective_fps"),
				"timing_origin":track.get("timing_origin"),"source_action_id":track.get("source_action_id"),"source_sprite_id":track.get("source_sprite_id"),"directions":directions,"direction_totals":direction_totals,"direction_durations":direction_durations,"cooked":true}
		entry["runtime_tracks"] = runtime_tracks
		actor.entries[entry_key(entry.inputs)] = entry
	return {"ok":true,"actor":actor}

## The recorded draw state of `direction` for the frame the original clock
## selected (`frame` with `offset` seconds into it), or the held end state.
static func state_for(entry: Dictionary, role: String, direction: int, frame: int, offset: float, ended: bool) -> int:
	var cooked: Dictionary = entry.tracks[role].directions[direction]
	if ended: return int(cooked.end_state)
	var state: int = -1
	for segment: int in range(cooked.seg_start[frame], cooked.seg_start[frame + 1]):
		state = cooked.seg_state[segment]
		if offset < cooked.seg_end[segment]: break
	return state if state >= 0 else int(cooked.end_state)

static func _material(blend: int) -> Material:
	if blend == CanvasItemMaterial.BLEND_MODE_MIX: return null
	# Multiply (original attr128) is the alpha-aware multiply material.
	return COMPOSITOR.blend_material(blend)

## --- Original attr128 (multiply) in the already-installed cooked pack ---------
## cooked-63fb1355-v2 was cooked while the Android copy-free policy drew own
## attr128 ("_mu") layers as MIX with alpha 0.5 (a translucent white film over
## actors; user report 2026-11-19/20 "케릭 뿌연건"). Original attr128 is the
## multiply kernel. The cooked items keep the layer pixels, so this pack is
## corrected at draw time without re-cooking: in this pack's 3,373 bundles a
## MIX item with modulate (1,1,1,0.5) is
##   - z >= 1 (SPR105 clothes / effect layers): own attr128. No bundle of this
##     pack has an attr1 (average) clothes layer (checked against list_*.spr:
##     the only such actors, 902/916/918/924/925/1090/2714, are not cooked);
##   - z <= 0: an average shadow (parent flags | 1), except in the bundles below
##     whose own body declaration is attr128 and which have no shadow layer
##     (59 of 3,373; the one shadowed attr128 body, 5969, stays as cooked).
## A pack cooked by the current cooker records BLEND_MODE_MUL itself, so the
## correction is bound to this pack's cooked id and ends with the next pin.
const LEGACY_MIX_HALF_COOKED_ID := "f35bb51523a1a8d439d649916a5351cf3d4ad56badaefd5ed50f9b2823590c0d"
const LEGACY_BODY_MULTIPLY_SPRITES: Array[int] = [1571, 1794, 2175, 2228, 2230, 2975, 3363, 3364, 3365, 3393, 3700, 4073, 4184, 4185,
	4410, 4539, 4631, 4655, 4656, 4785, 4846, 4847, 4848, 4849, 5524, 5532, 5561, 5637, 6082, 6387, 6388, 7093, 7095, 7116, 7117,
	7179, 7579, 7795, 7797, 9227, 9750, 10425, 10607, 13486, 13504, 13506, 13931, 17161, 17198, 17201, 17353, 17610, 19018, 20471,
	20472, 26186, 26187, 28665, 28684]
static var legacy_multiply_enabled: bool = true

static func legacy_multiply_scope(actor: CookedActor) -> int:
	if actor.legacy_multiply < 0:
		actor.legacy_multiply = 0
		if legacy_multiply_enabled and PINS.cooked_id == LEGACY_MIX_HALF_COOKED_ID:
			var sprite: String = actor.key.get_slice("_", actor.key.get_slice_count("_") - 1)
			actor.legacy_multiply = 2 if sprite.is_valid_int() and int(sprite) in LEGACY_BODY_MULTIPLY_SPRITES else 1
	return actor.legacy_multiply

## True when a legacy cooked item is an original attr128 layer (see above).
static func legacy_multiply_item(scope: int, blend: int, z: int, color: Color) -> bool:
	if scope <= 0 or blend != CanvasItemMaterial.BLEND_MODE_MIX: return false
	if not (is_equal_approx(color.a, 0.5) and is_equal_approx(color.r, 1.0) and is_equal_approx(color.g, 1.0) and is_equal_approx(color.b, 1.0)): return false
	return z >= 1 or scope == 2

## Shows `state` with `sprites` (children of `owner`, grown on demand): one
## Sprite2D per recorded item, page texture + region, in recorded draw order.
## Keep the last complete pose if any lazy page is temporarily unreadable.
static func apply_state(owner: Node2D, sprites: Array[Sprite2D], actor: CookedActor, state: int) -> bool:
	var items: PackedInt32Array = actor.index.states[state]
	var images: PackedInt32Array = actor.index.images
	var colors: PackedFloat32Array = actor.index.colors
	var count: int = items.size() / FORMAT.ITEM_STRIDE
	# Resolve each page once and hold its texture through application, even
	# when later page resolutions evict it from the shared reserve.
	var textures: Dictionary[int,Texture2D] = {}
	for at: int in range(0, items.size(), FORMAT.ITEM_STRIDE):
		var page: int = images[items[at] * 5]
		if textures.has(page): continue
		var texture: Texture2D = page_texture(actor, page)
		if texture == null: return false
		textures[page] = texture
	var legacy: int = legacy_multiply_scope(actor)
	while sprites.size() < count:
		var sprite := Sprite2D.new()
		sprite.name = "CookedLayer%d" % sprites.size()
		sprite.centered = false
		var cell_origin: Variant = owner.get("cell_origin")
		if cell_origin is Vector2: sprite.offset = cell_origin
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
		owner.add_child(sprite)
		sprites.append(sprite)
	for slot: int in range(sprites.size()):
		var sprite: Sprite2D = sprites[slot]
		if slot >= count:
			sprite.hide()
			continue
		var at: int = slot * FORMAT.ITEM_STRIDE
		var image: int = items[at] * 5
		var texture: Texture2D = textures[images[image]]
		if sprite.texture != texture: sprite.texture = texture
		sprite.region_rect = Rect2(images[image + 1], images[image + 2], images[image + 3], images[image + 4])
		sprite.position = Vector2(items[at + 1], items[at + 2])
		var blend: int = items[at + 3]
		var color_at: int = items[at + 6] * 4
		var color := Color(colors[color_at], colors[color_at + 1], colors[color_at + 2], colors[color_at + 3])
		if legacy_multiply_item(legacy, blend, items[at + 4], color):
			blend = CanvasItemMaterial.BLEND_MODE_MUL
			color.a = 1.0
		sprite.material = _material(blend)
		sprite.z_index = items[at + 4]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE if items[at + 5] == FORMAT.FILTER_INHERIT else items[at + 5] as CanvasItem.TextureFilter
		sprite.modulate = color
		sprite.show()
	return true

## --- Effect action domains -------------------------------------------------
## The installed 523 bank manifest has no source_action_domains, which the
## effect selection requires (every effect was rejected: 2,165 requests).
## The cook run derives them once from the same pinned pack's own evidence
## (bank/action-outcomes.jsonl.gz + source-family-scan-failures.jsonl.gz: every
## effective SPR action with or without compiled frames, except the 602
## actions the pack records without any target address) and ships them in the
## pinned cooked pack. current523_source_effect_selection.gd reads them from
## here instead of parsing the ~45 MB bank manifest.
const EFFECT_INDEX := "effects/effect_index.bin"
const EFFECT_INDEX_FORMAT := "twilight-cooked-effect-index-v1"
const EFFECT_DOMAIN_BASIS := "cook_time_effective_SPR_actions_from_pack_evidence;602_unaddressed_actions_absent"
static var _effect_index: Dictionary = {}
static var _effect_index_root: String = "-"

static func effect_index(manifest_sha: String) -> Dictionary:
	var folder: String = root()
	if folder != _effect_index_root:
		_effect_index_root = folder
		_effect_index = {}
		_stop_compacting()
		var path: String = folder.path_join(EFFECT_INDEX)
		if not folder.is_empty() and FileAccess.file_exists(path) and FileAccess.get_size(path) < 64 * 1024 * 1024:
			# decompress_dynamic supports only gzip/DEFLATE/Brotli: with ZSTD it
			# failed every time (523.652: marshalls.cpp "len < 4" here), the index
			# stayed empty and every source effect was rejected.
			var bytes: PackedByteArray = zstd_frame_bytes(FileAccess.get_file_as_bytes(path), 256 * 1024 * 1024)
			var value: Variant = bytes_to_var(bytes) if bytes.size() >= 4 else null
			if value is Dictionary and value.get("format") == EFFECT_INDEX_FORMAT and value.get("domains") is Dictionary and value.get("compiled") is Dictionary and value.get("excluded") is Dictionary:
				_effect_index = value
				_compact_left = [["excluded", value.excluded.keys(), 0], ["compiled", value.compiled.keys(), 0], ["domains", value.domains.keys(), 0]]
	if _effect_index.is_empty() or str(_effect_index.get("manifest_sha256", "")) != manifest_sha.to_lower(): return {}
	return _effect_index

## The index stays for the run, and most of it is repeated: 8,300 sprites list
## the same few hundred action lists, twice, and the rows of the excluded
## sprites are read only to explain a refusal. A few entries per frame (all at
## once took twice the read itself, in the frame of the first effect), equal
## lists become one and each of those rows its bytes (excluded_row). A reader
## finds the same answers all along. Nobody writes to the lists.
const COMPACT_BUDGET_USEC: int = 1000
static var _compact_left: Array = [] # [table, its keys, how many are done], the next one last
static var _compact_lists: Dictionary = {}

static func _stop_compacting() -> void:
	_compact_left = []
	_compact_lists = {}

## One frame's share; true while it had some work.
static func compact_effect_index_step(budget_usec: int = COMPACT_BUDGET_USEC) -> bool:
	if _compact_left.is_empty(): return false
	var until: int = Time.get_ticks_usec() + budget_usec
	while not _compact_left.is_empty():
		var job: Array = _compact_left[-1]
		var name: String = job[0]
		var keys: Array = job[1]
		var table: Dictionary = _effect_index[name]
		var end: int = mini(int(job[2]) + 32, keys.size())
		for at: int in range(job[2], end):
			var key: Variant = keys[at]
			var value: Variant = table[key]
			if name == "excluded":
				if value is Dictionary: table[key] = var_to_bytes(value)
			elif value is PackedInt32Array: table[key] = _compact_lists.get_or_add(value, value)
		job[2] = end
		if end == keys.size(): _compact_left.pop_back()
		if Time.get_ticks_usec() >= until: break
	if _compact_left.is_empty(): _stop_compacting()
	return true

## The evidence row of an excluded sprite, from a compact or a plain index.
static func excluded_row(index: Dictionary, key: String) -> Dictionary:
	var row: Variant = index.excluded[key]
	return bytes_to_var(row) if row is PackedByteArray else row

## Decompresses one ZSTD frame written by PackedByteArray.compress(ZSTD),
## sized from the frame header's content size (no guessing, no failed tries).
## Empty when it is not such a frame, has no content size or exceeds `limit`.
static func zstd_frame_bytes(data: PackedByteArray, limit: int) -> PackedByteArray:
	if data.size() < 6 or data.decode_u32(0) != 0xFD2FB528: return PackedByteArray()
	var descriptor: int = data[4]
	var size_flag: int = descriptor >> 6
	var single_segment: bool = (descriptor >> 5) & 1 == 1
	var at: int = 5 + (0 if single_segment else 1) + [0, 1, 2, 4][descriptor & 3]
	var field: int = [1 if single_segment else 0, 2, 4, 8][size_flag]
	if field == 0 or data.size() < at + field: return PackedByteArray()
	var content: int = 0
	match field:
		1: content = data[at]
		2: content = data.decode_u16(at) + 256
		4: content = data.decode_u32(at)
		8: content = data.decode_s64(at)
	if content <= 0 or content > limit: return PackedByteArray()
	var out: PackedByteArray = data.decompress(content, FileAccess.COMPRESSION_ZSTD)
	return out if out.size() == content else PackedByteArray()

static func write_effect_index(path: String, index: Dictionary) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_buffer(var_to_bytes(index).compress(FileAccess.COMPRESSION_ZSTD))
	file.close()
	return OK
