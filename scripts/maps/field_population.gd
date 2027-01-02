extends Node
class_name FieldPopulation
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

const COORD = preload("res://scripts/maps/world_coordinates.gd")
const DIRECTOR = preload("res://scripts/monsters/boss_director.gd")
const SOURCE_SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const BOSS_HUD = preload("res://scripts/monsters/boss_hud.gd")
const MAX_POOL: int = 64
const IDLE_POOL_TARGET: int = 16
const MAP_CHANGE_POOL_TARGET: int = 8
const IDLE_POOL_AGE_MS: int = 30000
const SOURCE_M_PORT = preload("res://scripts/monsters/base508_monster_spawn_port.gd")
const SOURCE_M_ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const SOURCE_DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const AI_POLICY = preload("res://scripts/monsters/monster_ai_policy.gd")
const SPAWN_POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
var world: Node
var field: PlayableField
var slots: Array[Dictionary] = []
## The open records by kind. A source field names up to 1,400 kinds and meets a
## few dozen, so the others are put away as bytes after the entry (_fold_step):
## read one with record_of().
var records: Dictionary = {}
## Kind -> [group, start, end, host map, allow_contextual] of its source record;
## a group is [unpacked size, zstd bytes] of FOLD_GROUP records, which repeat
## most of each other. Kept when the record is opened again; it never changes.
var _folded: Dictionary = {}
## Source kinds still to put away, and the kinds asked for, oldest first. The
## last USED_KINDS of those stay open, so a slot's next life finds its own record.
var _fold_queue: Array = []
var _used: Dictionary = {}
const USED_KINDS: int = 256
const FOLD_BUDGET_USEC: int = 300
const FOLD_GROUP: int = 4

func record_of(kind: String) -> Dictionary:
	var open: Variant = records.get(kind)
	if not open is Dictionary:
		if not _folded.has(kind): return {}
		var held: Array = _folded[kind]
		var group: Array = held[0]
		open = bytes_to_var((group[1] as PackedByteArray).decompress(group[0], FileAccess.COMPRESSION_ZSTD).slice(held[1], held[2]))
		records[kind] = open
	_used.erase(kind)
	_used[kind] = true
	if _used.size() > USED_KINDS:
		var oldest: String = _used.keys()[0]
		_used.erase(oldest)
		if _folded.has(oldest): records.erase(oldest)
		elif _foldable(records.get(oldest), oldest): _fold_queue.append(oldest)
	return open

func has_record(kind: String) -> bool:
	return records.has(kind) or _folded.has(kind)

## Every kind this field knows, open or put away.
func record_kinds() -> Array:
	return records.keys() + _folded.keys().filter(func(kind: String) -> bool: return not records.has(kind))

static func _source_record(record: Variant, kind: String) -> bool:
	return record is Dictionary and record.get("source_m_current523_final") == true and record.get("source_m_catalog_key") == kind

## The old actor pack's records stay open: current523_source_population refuses them.
static func _foldable(record: Variant, kind: String) -> bool:
	return _source_record(record, kind) and str(record.get("source_m_asset_manifest_path", "")).is_empty()

## Puts the records of `kinds` into `into` as one group.
static func _fold(rows: Dictionary, kinds: Array, into: Dictionary) -> void:
	if kinds.is_empty(): return
	var bytes := PackedByteArray()
	var group: Array = [0, null]
	for kind: String in kinds:
		var record: Dictionary = rows[kind]
		var start: int = bytes.size()
		bytes.append_array(var_to_bytes(record))
		into[kind] = [group, start, bytes.size(), record.get("source_m_runtime_host_map"), record.get("source_m_allow_contextual")]
	group[0] = bytes.size()
	# slice: compress() leaves the room of the unpacked size behind.
	group[1] = bytes.compress(FileAccess.COMPRESSION_ZSTD).slice(0)

## Puts away the kinds nothing has asked for, a group per frame; then what the
## Lands left before still hold open.
func _fold_step(budget_usec: int = FOLD_BUDGET_USEC) -> void:
	var started: int = Time.get_ticks_usec()
	while not _fold_queue.is_empty():
		var kinds: Array = []
		while not _fold_queue.is_empty() and kinds.size() < FOLD_GROUP:
			var kind: String = _fold_queue.pop_back()
			if _used.has(kind) or not records.has(kind): continue
			if _folded.has(kind): records.erase(kind)
			elif not kind in kinds: kinds.append(kind)
		_fold(records, kinds, _folded)
		for kind: String in kinds: records.erase(kind)
		if Time.get_ticks_usec() - started >= budget_usec: return
	for entry: Array in _source_records_by_scope:
		var left: Dictionary = entry[1]
		while not left.is_empty():
			var closing: Dictionary = {}
			while not left.is_empty() and closing.size() < FOLD_GROUP:
				var kind: String = _any_key(left)
				if _foldable(left[kind], kind) and not entry[3].has(kind): closing[kind] = left[kind]
				left.erase(kind)
			_fold(closing, closing.keys(), entry[3])
			if Time.get_ticks_usec() - started >= budget_usec: return

static func _any_key(rows: Dictionary) -> String:
	for key: Variant in rows: return str(key)
	return ""

var _previous_source_record_scope: Dictionary = {}
## Records of the last few source scopes ([scope, open records, confirmed
## empties, records put away], newest last). A
## land change used to rebuild every region's roster record of the map it
## left as soon as the player came back (land 4: 1,355 regions, ~0.3 s on a
## desktop and ~1.6 s on the phone per arrival). Each kept record is still
## checked against its region before reuse, as the previous scope's were.
const SOURCE_RECORD_SCOPES := 3
## The start field (Land 4, 아덴) is kept outside that limit: after three
## other Lands the phone rebuilt its 1,355 records on return (523.1380:
## pop.roster 1355 calls, 0.89 s of a 2.0 s entry). Measured resident cost of
## the kept set: ~11-13.5 MB (2026-12-08, coordinator's limit 20 MB).
const PINNED_SOURCE_LAND := 4
var _source_records_by_scope: Array = []
## Regions of the current population whose roster lookup was a confirmed
## empty (base508_source_roster.for_spawn_lookup "confirmed": the loaded
## definitions give this exact tuple no roster), keyed by
## "<source_m_key>|<host map>|<allow_contextual>" so two regions can never
## share or overwrite an entry. Kept and dropped together with the records
## of the same scope (_keep_source_records / _take_source_records). Without
## it every return re-asked the same tuples (pack CI and local: 2 regions of
## 아덴, npc 714 and 50562, 234-476 ms per return); a lookup that is empty for
## any other reason (definitions not open, a row that cannot be read) is not
## remembered and is asked again.
var _source_empty_rosters: Dictionary = {}
## The confirmed empties kept with the scope this population reuses.
var _reused_empty_rosters: Dictionary = {}
var _reused_folded: Dictionary = {}
## Roster lookup (tests replace it); base508_source_roster.for_spawn_lookup.
var _roster_lookup: Callable = SOURCE_M_ROSTER.for_spawn_lookup
var boss_director: TwilightBossDirector = DIRECTOR.new()
var wake_clock: float = 0.0
var generation: int = 0
## Every monster here is a TwilightMonster. Members and function heads name its
## native type on purpose: see monster_visual.gd `actor`.
var available: Array[CharacterBody2D] = []
var available_since: Dictionary = {}
var pool_root: Node2D
var boss_hud: CanvasLayer
var summons: Array[Dictionary] = []
## When the next boss an item brought to this field leaves (Unix time), 0 without one.
var summoned_until: float = 0.0
var pending_initial_spawns: Array[Dictionary] = []
var pending_spawn_ids: Dictionary = {}
# TWILIGHT: one second from death, not from the preceding 0.4 s wake.
# Equal delays keep deadlines ordered. Only inspect the head on idle frames.
const HUNT_RESPAWN_SECONDS: float = 1.0
var _hunt_clock: float = 0.0
var _hunt_due: Dictionary = {}
var _hunt_head: int = 0
var _hunt_tail: int = 0
## Dead monsters of a listed hunting spot (region "hotspot",
## field_hotspots523) wait here for the next frame instead of the delay above;
## the empty slots of a spot the player comes to, SPOT_FILL_SECONDS apart.
## One leaves per frame at most; a spot the player left hands its slot back to
## the ordinary sweep, which parks it.
## A spot out of spawning reach is not tried at all. One without a free point
## asks INSTANT_TRIES times, then like any failed search, SPOT_RETRY_MAX at most.
const INSTANT_RETRY_SECONDS: float = 0.25
const INSTANT_TRIES: int = 3
const SPOT_RETRY_MAX: float = 4.0
const SPOT_FILL_SECONDS: float = 0.2
var _instant_due: Array[Dictionary] = []
const INITIAL_SPAWNS_PER_FRAME: int = 3
# A slot whose spawn search fails (full or unreachable region) retried every
# 2 s. On aden_world 27 such slots each ran up to 64x96 floor probes in the
# same frame: a ~150 ms stall every 2 s during play. Repeated failures now
# back off (2, 4, 8 ... 60 s) with jitter so they never line up, a success
# resets the delay, and one wake spends at most SPAWN_SEARCH_BUDGET_USEC on
# normal respawn searches (the rest wait for the next wake). Bosses keep
# their own cadence.
const SPAWN_RETRY_MIN: float = 2.0
const SPAWN_RETRY_MAX: float = 60.0
const SPAWN_SEARCH_BUDGET_USEC: int = 6000
var retry_jitter := RandomNumberGenerator.new()
const INITIAL_SPAWN_BUDGET_USEC: int = 4000
## After a map's first fill, respawns are paced: each spawn builds an actor
## (setup, art, collision), ~100 ms on the phone, and auto hunting kept
## several respawning every second (2026-11-15 523.504: field_population
## 498 ms of CPU per second at 4 fps). Bosses are never paced.
const FILL_SECONDS: float = 12.0
const STEADY_SPAWNS_PER_SECOND: float = 1.5
const STEADY_SPAWN_BURST: float = 3.0
var _fill_remaining: float = 0.0
var _spawn_tokens: float = 0.0

## True when a non-boss spawn may run now (and consumes one token).
func _take_spawn_token() -> bool:
	if _fill_remaining > 0.0: return true
	if _spawn_tokens < 1.0: return false
	_spawn_tokens -= 1.0
	return true

func _ready() -> void:
	pool_root = Node2D.new()
	pool_root.name = "DormantMonsterPool"
	add_child(pool_root)
	pool_root.hide()
	boss_hud = BOSS_HUD.new()
	boss_hud.controller = self
	add_child(boss_hud)

func configure(controller: Node, value: PlayableField) -> void:
	# Steps are frame hitch details ("pop.<step>"): map entry frames on the
	# phone were almost all "other" (523.1250).
	var mark: int = FRAME_HITCH.now()
	capture_bosses()
	_clear_summons()
	var previous_world: Node = world
	var previous_map: String=str(field.data.map_id) if field!=null else ""
	var next_map: String=str(value.data.map_id) if value!=null else ""
	if previous_map!=next_map:
		_trim_pool(MAP_CHANGE_POOL_TARGET,true)
		preload("res://scripts/animation/animation_catalog.gd").release_region_frames()
		# Like the original client's scene change: the previous map's actors are
		# gone, so caches drop their own strong reserves (live owners keep theirs).
		preload("res://scripts/monsters/monster_art.gd").release_unused()
	mark = FRAME_HITCH.detail_next("pop.release", mark)
	generation += 1
	world = controller
	field = value
	slots.clear()
	_boss_slot_count = -1
	_hidden_slot_count = -1
	_reset_parking()
	pending_initial_spawns.clear()
	pending_spawn_ids.clear()
	_hunt_due.clear()
	_instant_due.clear()
	_hunt_clock = 0.0
	_hunt_head = 0
	_hunt_tail = 0
	wake_clock = 0.
	_fill_remaining = FILL_SECONDS
	_spawn_tokens = STEADY_SPAWN_BURST
	_build_tokens = BUILD_BURST
	_build_clock_usec = -1
	set_process(field != null)
	if field == null:
		if controller != previous_world: _previous_source_record_scope.clear(); _source_records_by_scope.clear(); _source_empty_rosters.clear(); _reused_empty_rosters.clear(); _folded = {}; _reused_folded = {}; _fold_queue.clear(); _used.clear()
		return
	var scope: Dictionary = _source_record_scope_for(field)
	var previous_records: Dictionary = {}
	_reused_empty_rosters = {}
	if controller != previous_world:
		_source_records_by_scope.clear()
		records.clear()
		_folded = {}
	else:
		if not _previous_source_record_scope.is_empty() and not (records.is_empty() and _folded.is_empty()):
			_keep_source_records(_previous_source_record_scope,records)
		_reused_empty_rosters = {}
		if not scope.is_empty(): previous_records = _take_source_records(scope)
		records = {}
		_folded = {}
	var previous_folded: Dictionary = _reused_folded
	_reused_folded = {}
	_fold_queue.clear()
	_used.clear()
	_source_empty_rosters = {}
	_previous_source_record_scope = scope
	var reviewed:Dictionary={}
	mark = FRAME_HITCH.detail_next("pop.scope", mark)
	for record: Dictionary in world.monster_db:
		if not bool(record.get("catalog_only", false)): records[str(record.name)] = record
		elif preload("res://scripts/monsters/monster_catalog.gd").reviewed_record_allowed(record):reviewed[str(record.get("sourceId",""))]=record
	mark = FRAME_HITCH.detail_next("pop.records", mark)
	# Catalog-only identities opt in through an exact verified source region.
	for region: Dictionary in field.data["monster_spawn"]:
		if region.has("source_m_key"):
			var source_key: String = str(region.source_m_key)
			var allow_contextual: bool = bool(region.get("source_m_allow_contextual", false))
			if _folded.has(source_key) and region.monster_types == [source_key] and _folded[source_key][4] == allow_contextual:
				pass # a kind put away on an earlier visit, or named by two regions
			elif previous_folded.has(source_key) and previous_folded[source_key][3] == next_map and previous_folded[source_key][4] == allow_contextual:
				if region.monster_types != [source_key]: continue
				_folded[source_key] = previous_folded[source_key]
				records.erase(source_key)
			else:
				var native_record: Dictionary = previous_records.get(source_key, {})
				if not _source_record(native_record, source_key) \
					or native_record.get("source_m_runtime_host_map") != next_map or native_record.get("source_m_allow_contextual") != allow_contextual:
					native_record = _roster_for(source_key, next_map, allow_contextual)
				if native_record.is_empty() or region.monster_types != [source_key]: continue
				records[source_key] = native_record
				_folded.erase(source_key)
				if _foldable(native_record, source_key): _fold_queue.append(source_key)
		if region.has("source_game_id"):
			var source:Dictionary=reviewed.get(str(region.source_game_id),{})
			if source.is_empty() or str(source.get("source_npc_id",""))!=str(region.source_npc_id) or region.monster_types!=[str(source.name)]:continue
			records[str(source.name)]=source
		for index: int in range(int(region["max_count"])):
			var slot: Dictionary = {"region":region,"index":index,"slot_id":slots.size(),"monster":null,"remaining":0.0,"has_spawned":false}
			slots.append(slot)
			if ALBINO_LAB.waits(region):
				# Every entry is a new fight: nothing of an earlier one is kept.
				boss_director.states.erase(boss_director.key(next_map, region))
				slot.remaining = INF
				continue
			if _zone_active(region):
				# Boss state is restored immediately. Normal PNG populations fill in
				# bounded batches while retaining their authored slot and RNG order.
				if region.has("local_habitat") or (region.has("source_game_id") and str(region.get("mode","normal"))!="boss"):
					pending_initial_spawns.append(slot)
					pending_spawn_ids[int(slot.slot_id)]=true
				else:
					var spawn_started: int = FRAME_HITCH.now()
					_spawn_slot(slot)
					FRAME_HITCH.detail("pop.spawn_now", spawn_started)
	SUMMONED_BOSS.restore(self)
	FRAME_HITCH.detail("pop.slots", mark)
	_preadmit_done.clear()
	_preadmit_records.clear()
	_kind_bound.clear()
	_boss_prewarm_queue.clear()
	_boss_prewarm_done.clear()
	_boss_loading_prewarmed = false
	_idle_drop_queue.clear()
	_spawned_drop_kinds.clear()
	_idle_ground_queue.clear()
	_idle_ground_seen.clear()
	_idle_ground_context = {}
	_preadmit_in_play = false
	if not is_inside_tree() or _loading_shown(): _preadmit_active_kinds()
	else:
		# Entered without a loading screen: each kind's projection (~0.25 s
		# on the phone) would land in this one gameplay frame. Spread it.
		_preadmit_in_play = true

## A source record joins one authored spawn tuple and its host map. Reuse it
## only from the preceding population of the same verified Land. The actor
## cleanup calls configure(null) between these two populations and keeps the
## existing records throughout. Slots, boss state and pre-admission rebuild.
func _keep_source_records(scope: Dictionary, kept: Dictionary) -> void:
	_take_source_records(scope)
	_source_records_by_scope.append([scope,kept,_source_empty_rosters,_folded])
	var unpinned: int = _source_records_by_scope.filter(func(entry: Array) -> bool: return not _pinned_scope(entry[0])).size()
	var index: int = 0
	while unpinned > SOURCE_RECORD_SCOPES and index < _source_records_by_scope.size():
		if _pinned_scope(_source_records_by_scope[index][0]):
			index += 1
			continue
		_source_records_by_scope.remove_at(index)
		unpinned -= 1

static func _pinned_scope(scope: Dictionary) -> bool:
	return int(scope.get("land_id", -1)) == PINNED_SOURCE_LAND

## The kept records of `scope` ({} when none), removed from the kept list.
## Also sets _reused_empty_rosters to that scope's confirmed empties.
func _take_source_records(scope: Dictionary) -> Dictionary:
	_reused_empty_rosters = {}
	_reused_folded = {}
	for index: int in range(_source_records_by_scope.size()):
		if _source_records_by_scope[index][0] == scope:
			var found: Dictionary = _source_records_by_scope[index][1]
			if _source_records_by_scope[index].size() > 2: _reused_empty_rosters = _source_records_by_scope[index][2]
			if _source_records_by_scope[index].size() > 3: _reused_folded = _source_records_by_scope[index][3]
			_source_records_by_scope.remove_at(index)
			return found
	return {}

static func _empty_roster_key(source_key: String, host_map: String, allow_contextual: bool) -> String:
	return "%s|%s|%s" % [source_key, host_map, str(allow_contextual)]

## One region's roster record ({} for none). A confirmed empty kept with the
## reused scope is not asked again; a new confirmed empty is remembered for
## this population; any other empty is asked again next time.
func _roster_for(source_key: String, host_map: String, allow_contextual: bool) -> Dictionary:
	var key: String = _empty_roster_key(source_key, host_map, allow_contextual)
	if _reused_empty_rosters.has(key):
		_source_empty_rosters[key] = true
		return {}
	var roster_started: int = FRAME_HITCH.now()
	var looked: Dictionary = _roster_lookup.call(source_key, host_map, allow_contextual)
	FRAME_HITCH.detail("pop.roster", roster_started)
	var record: Dictionary = looked.get("record", {})
	if record.is_empty() and looked.get("confirmed", false) == true: _source_empty_rosters[key] = true
	return record

func _source_record_scope_for(value: PlayableField) -> Dictionary:
	if not value.get_meta("current523_generic_field", false): return {}
	var spawns: Dictionary = value.get_meta("current523_spawn_summary", {})
	var link_pin: String = str(spawns.get("manifest_sha256", ""))
	var terrain_pin: String = str(value.get("catalog_sha256"))
	if not spawns.get("ok", false) or link_pin.is_empty() or terrain_pin.is_empty(): return {}
	var definitions: Dictionary = SOURCE_DEFINITIONS.identity()
	if definitions.is_empty(): return {}
	return {"map_id": str(value.data.map_id), "land_id": int(value.data.get("source_land_id", -1)), "definitions": definitions, "generation": SOURCE_DEFINITIONS.cache_generation(), "links": link_pin, "terrain": terrain_pin}

## The first actor of a monster kind admits that kind's original NPC closure
## (patch523_npc_catalog.project_actor_record, ~0.25 s on the phone), which
## used to land in a gameplay frame right after entering a map. While the map
## is being entered (configure runs under the map change), each kind that the
## active regions will spawn takes that same projection once now. Only the
## kind's admission is done: no actor, slot, RNG draw or spawn timer changes.
## Regions whose kinds are admitted ahead: the active ones, or, for a jump
## being prepared, those around the destination.
func _preadmit_region(region: Dictionary, at: Vector2) -> bool:
	if not at.is_finite(): return _zone_active(region)
	var r: Variant = region.get("rect")
	if r is Array and (r as Array).size() == 4:
		return Rect2(float(r[0]),float(r[1]),float(r[2]),float(r[3])).grow(1600.0).has_point(at)
	return false

## What the last map entry admitted ahead (diagnostics and tests).
var last_preadmit: Dictionary = {}

func _preadmit_active_kinds(at: Vector2 = Vector2.INF, budget_usec: int = -1) -> Dictionary:
	var stats: Dictionary = {"kinds":0,"no_record":0,"refused":0,"unported":0,"no_npc":0,"projected":0,"more":false}
	if field == null or world == null: return stats
	var service: Variant = world.get("patch523_npc_spells") if world != null else null
	var catalog: Variant = service.get("catalog") if service != null else null
	if catalog == null or not catalog.has_method("project_actor_record"): return stats
	var started: int = FRAME_HITCH.now()
	var admitted: Variant = catalog.get("admitted_source_identities")
	stats["admitted_before"] = (admitted as Dictionary).size() if admitted is Dictionary else -1
	var map_id: String = str(field.data.map_id)
	var host_map: String = preload("res://scripts/monster.gd").spawn_host_map_id(world)
	var base508: Script = preload("res://scripts/lineagem_base508.gd")
	var seen: Dictionary = {}
	var drop_kinds: Array[Dictionary] = []
	# Each projection below validates its own encounter against the same
	# verified definition selection. The batch cannot yield or install a pack.
	SPAWN_POLICY.begin_settings_scope()
	for region: Dictionary in field.data["monster_spawn"]:
		if stats.more: break
		if not _preadmit_region(region, at): continue
		for name_value: Variant in _entry_kinds(region):
			if seen.has(str(name_value)): continue
			seen[str(name_value)] = true
			# Kinds this map entry already projected would return at once.
			if _preadmit_done.has(str(name_value)):
				if budget_usec < 0 and _preadmit_records.has(str(name_value)): drop_kinds.append({"record":_preadmit_records[str(name_value)], "region":region})
				continue
			# In play (budget_usec >= 0): at least one kind per call, then only
			# while the frame budget lasts; the rest follow on later frames.
			if budget_usec >= 0 and stats.projected > 0 and FRAME_HITCH.now() - started >= budget_usec:
				stats.more = true
				break
			stats.kinds += 1
			var bound: Dictionary = _kind_npc_record(str(name_value), map_id, host_map, stats)
			if bound.is_empty(): continue
			_kind_bound[str(name_value)] = bound
			var projected: Variant = catalog.project_actor_record(base508.npc_record(int(bound.source_m_npc_id), bound))
			if projected is Dictionary:
				_preadmit_records[str(name_value)] = projected
				if budget_usec < 0: drop_kinds.append({"record":projected, "region":region})
				# Admitted in play: its drop membership follows in idle frames.
				else: _queue_idle_drop(projected, region, catalog)
			_preadmit_done[str(name_value)] = true
			stats.projected += 1
	SPAWN_POLICY.end_settings_scope()
	FRAME_HITCH.detail("spawn.preadmit_kinds", started)
	admitted = catalog.get("admitted_source_identities")
	stats["admitted_after"] = (admitted as Dictionary).size() if admitted is Dictionary else -1
	stats["catalog_error"] = str(catalog.get("error"))
	last_preadmit = stats
	# Under a loading screen (every caller without a budget): the field's boss
	# bodies too, so a boss appearing in play does not build its body then.
	if budget_usec < 0:
		_prewarm_boss_bodies(false)
		_prewarm_kind_drops(drop_kinds, catalog, at)
		_prewarm_trial_tower_areas()
		# The original level-up scene, so the first level-up only resets it.
		if world.has_method("prewarm_level_up_presentation"): world.prewarm_level_up_presentation()
		preload("res://scripts/animation/effect_prewarm523.gd").prepare(world)
	return stats

## A 시련의 탑 floor: its 100 original "use only here" rectangles
## (ConsumeTerritoryClass 10353) are read now, under the loading screen. The
## first 시련의 탑 coin use built them in its own frame (PC 47.7 ms); every
## later use reads the cached rectangles (PC 7-16 us). Read only: the same
## value the use check builds; nothing is spent, granted or drawn.
const TRIAL_TOWER_AREAS = preload("res://scripts/loot/source523_item_effects.gd")
var last_trial_tower_prewarm: Dictionary = {}

func _prewarm_trial_tower_areas() -> void:
	last_trial_tower_prewarm = {}
	var definition: Variant = field.get("definition") if field != null else null
	var land: int = int((definition as Dictionary).get("source_land_id", 0)) if definition is Dictionary else 0
	if not TwilightWorld.trial_tower_land(land): return
	var started: int = FRAME_HITCH.now()
	var areas: Variant = TRIAL_TOWER_AREAS.consume_areas([10353])
	FRAME_HITCH.detail("tower.prewarm_areas", started)
	last_trial_tower_prewarm = {"land": land, "areas": (areas as Array).size() if areas is Array else -1}

## Drop memberships prepared at map entry under a loading screen. The first
## kill of a kind used to build its original drop membership in that kill's
## frame (phone: drop.candidates 440-590 ms of a 640-760 ms frame). The kinds
## just admitted take that same read now (patch523_monster_drops.prewarm), the
## nearest first, within DROP_PREWARM_LOADING_USEC and at most as many kinds
## as the bounded membership cache retains. Loot chances, candidates and RNG
## draws are unchanged; a kind left out builds on its first kill as before.
const DROP_PREWARM_LOADING_USEC: int = 3000000
const PATCH523_DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
var last_drop_prewarm: Dictionary = {}

func _prewarm_kind_drops(kinds: Array[Dictionary], catalog: Variant, at: Vector2) -> Dictionary:
	var summary: Dictionary = {"kinds":kinds.size(),"warmed":0,"cached":0,"not_admitted":0,"skipped":0}
	last_drop_prewarm = summary
	var loot_catalog: Variant = world.get("loot_catalog") if world != null else null
	if not loot_catalog is Dictionary: return summary
	if kinds.is_empty():
		# A town: no kind lives here yet. The two one-time reads every kind
		# shares are still taken under this loading screen, not in the field.
		PATCH523_DROPS.drop_item_ids(0)
		IDLE_DROPS.prime_catalog(loot_catalog)
		return summary
	var origin: Vector2 = at
	if not origin.is_finite():
		var player: Variant = world.get("player")
		origin = (player as Node2D).global_position if player is Node2D else Vector2.ZERO
	var ordered: Array[Dictionary] = []
	for kind: Dictionary in kinds:
		var distance: float = INF
		var r: Variant = kind.region.get("rect")
		if r is Array and (r as Array).size() == 4:
			distance = Rect2(float(r[0]),float(r[1]),float(r[2]),float(r[3])).get_center().distance_to(origin)
		ordered.append({"record":kind.record, "distance":distance, "drop_npc":int(kind.region.get("boss_drop_npc_id", -1))})
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
	var started: int = FRAME_HITCH.now()
	if not ordered.is_empty(): preload("res://scripts/loot/bag_substitute_index.gd").ensure()
	var seen: Dictionary = {}
	var ground_ids: Dictionary = {}
	for kind: Dictionary in ordered:
		var identity: Dictionary = PATCH523_DROPS.substitute_identity(PATCH523_DROPS.identity(kind.record, catalog), int(kind.drop_npc))
		if not PATCH523_DROPS.native(identity) or identity.get("current_source_admitted") != true:
			summary.not_admitted += 1
			continue
		var npc_id: int = int(identity.source_npc_id)
		if seen.has(npc_id): continue
		seen[npc_id] = true
		if PATCH523_DROPS.membership_cached(npc_id):
			summary.cached += 1
			continue
		if seen.size() > PATCH523_DROPS.DOCUMENT_CACHE_LIMIT:
			summary.skipped += 1
			continue
		# Out of loading time (the phone's 3 s ran out before every kind): the
		# kind is warmed in idle frames instead (_idle_prewarm_step).
		if FRAME_HITCH.now() - started >= DROP_PREWARM_LOADING_USEC:
			summary.skipped += 1
			if IDLE_DROPS.append_kind(_idle_drop_queue, identity):
				summary["queued"] = int(summary.get("queued", 0)) + 1
			continue
		preload("res://scripts/loot/reward_row_drops523.gd").prepare(identity)
		var groups: Dictionary = PATCH523_DROPS.prewarm(identity, loot_catalog)
		if PATCH523_DROPS.membership_cached(npc_id): summary.warmed += 1
		for group: Variant in groups.values():
			if group is Dictionary and not group.get("retired_label", false): ground_ids[int(group.get("item_class_id", -1))] = true
	FRAME_HITCH.detail("drop.prewarm_entry", started)
	summary["ground"] = _prewarm_ground_pictures(ground_ids.keys())
	# Kept in the phone's frame hitch report (counters of the entry window).
	FRAME_HITCH.count("drop.prewarm_warmed", int(summary.warmed))
	FRAME_HITCH.count("drop.prewarm_cached", int(summary.cached))
	FRAME_HITCH.count("drop.prewarm_skipped", int(summary.skipped))
	FRAME_HITCH.count("drop.prewarm_queued", int(summary.get("queued", 0)))
	FRAME_HITCH.count("ground.prewarm_selected", int(summary.ground.get("selected", 0)))
	FRAME_HITCH.count("ground.prewarm_queued", int(summary.ground.get("queued", 0)))
	return summary

## The first floor picture of an item (drop.view, phone ~100 ms on the first
## kill) opened the original item table, the SP2 bank index and the item's
## SP2 member there. Under the same loading screen, the floor selection of the
## warmed kinds' candidate items runs once (read only: nothing is spawned,
## kept or drawn), so those first opens and member checks happen now.
const GROUND_PREWARM_LOADING_USEC: int = 600000
const GROUND_PREWARM_MAX: int = 32

func _prewarm_ground_pictures(item_ids: Array) -> Dictionary:
	var summary: Dictionary = {"requested":item_ids.size(),"selected":0,"other":0}
	if item_ids.is_empty(): return summary
	var started: int = FRAME_HITCH.now()
	var bank: GDScript = preload("res://scripts/resources/current523_source_bank.gd")
	var selection: GDScript = preload("res://scripts/resources/current523_source_ground_selection.gd")
	var context: Dictionary = {}
	var player: Variant = world.get("player") if world != null else null
	if is_instance_valid(player) and player.get("source_visual_context") is Dictionary: context = player.get("source_visual_context").duplicate(true)
	# Typed: a literal passed through the untyped `bank` handle is an untyped
	# Array, which source_tables(Array[String]) refused with a script error
	# on every map entry with drops (the prewarm then did nothing).
	var tables: Array[String] = ["ItemClass"]
	if not bank.source_tables(context, tables).get("ok", false): return summary
	item_ids.sort()
	var done: int = 0
	for index: int in mini(item_ids.size(), GROUND_PREWARM_MAX):
		if FRAME_HITCH.now() - started >= GROUND_PREWARM_LOADING_USEC: break
		done = index + 1
		_idle_ground_seen[int(item_ids[index])] = true
		var row: Dictionary = bank.table_row("ItemClass", int(item_ids[index]))
		if row.is_empty(): summary.other += 1; continue
		if selection.select(row, context).get("ok", false): summary.selected += 1
		else: summary.other += 1
	# Beyond GROUND_PREWARM_MAX or the loading time: one item per idle step.
	for index: int in range(done, item_ids.size()): _queue_idle_ground(int(item_ids[index]))
	summary["queued"] = item_ids.size() - done
	FRAME_HITCH.detail("drop.prewarm_ground", started)
	return summary

## Entry work the loading time did not cover, continued in play
## (_idle_prewarm_step, IDLE_PREWARM_FRAME_USEC per frame once the entry's
## own work is done): drop memberships of kinds out of loading time or
## admitted in play, warmed one dropped item entry per unit and then built
## (patch523_monster_drops.prewarm), and floor pictures of their candidate
## items, one item per unit. Each frame takes at least one unit, then stops
## at the budget. Read only: the same caches the first kill fills; no RNG,
## spawn or loot change. Cleared on configure().
const IDLE_DROPS = preload("res://scripts/maps/idle_drop_read.gd")
const IDLE_PREWARM_FRAME_USEC: int = 2000
var _idle_drop_queue: Array[Dictionary] = []
var _idle_ground_queue: Array[int] = []
var _idle_ground_seen: Dictionary = {}
var _idle_ground_context: Dictionary = {}

func _queue_idle_drop(record: Dictionary, region: Dictionary, catalog: Variant) -> void:
	var identity: Dictionary = PATCH523_DROPS.substitute_identity(PATCH523_DROPS.identity(record, catalog), int(region.get("boss_drop_npc_id", -1)))
	if not PATCH523_DROPS.native(identity) or identity.get("current_source_admitted") != true: return
	var npc_id: int = int(identity.source_npc_id)
	if PATCH523_DROPS.membership_cached(npc_id): return
	IDLE_DROPS.append_kind(_idle_drop_queue, identity)

## A kind that starts to live after the entry: a region the player walked into.
## Only the regions around the entry were prepared, so the first kill out there
## built its membership in that kill's frame. Once per kind and map entry, with
## the drop identity the actor already carries (a boss's substitute included).
var _spawned_drop_kinds: Dictionary = {}

func _queue_spawned_drop(identity: Dictionary) -> void:
	var npc_id: int = int(identity.get("source_npc_id", -1))
	if npc_id < 0 or _spawned_drop_kinds.has(npc_id): return
	_spawned_drop_kinds[npc_id] = true
	if not PATCH523_DROPS.native(identity) or identity.get("current_source_admitted") != true: return
	if PATCH523_DROPS.membership_cached(npc_id): return
	IDLE_DROPS.append_kind(_idle_drop_queue, identity.duplicate(false))

func _queue_idle_ground(item_id: int) -> void:
	if item_id < 0 or _idle_ground_seen.has(item_id): return
	_idle_ground_seen[item_id] = true
	_idle_ground_queue.append(item_id)

## True while entry work waits for idle frames (tests and diagnostics).
func idle_prewarm_pending() -> bool:
	return not _idle_drop_queue.is_empty() or not _idle_ground_queue.is_empty()

func _idle_prewarm_step() -> void:
	var started: int = FRAME_HITCH.now()
	var units: int = 0
	while idle_prewarm_pending() and (units == 0 or FRAME_HITCH.now() - started < IDLE_PREWARM_FRAME_USEC):
		units += 1
		if _idle_drop_queue.is_empty():
			var ground_started := FRAME_HITCH.now()
			_idle_ground_unit()
			FRAME_HITCH.detail("drop.idle_picture", ground_started)
			break
		var head: Dictionary = _idle_drop_queue[0]
		var binding: bool = head.items != null and int(head.index) >= head.items.size()
		# Don't start the unsliced owner bind at the end of an item slice.
		if binding and units > 1: break
		_idle_drop_unit(maxi(1, IDLE_PREWARM_FRAME_USEC - (FRAME_HITCH.now() - started)))
		if binding: break
	FRAME_HITCH.detail("drop.idle_prewarm", started)

func _idle_drop_unit(budget_usec: int = IDLE_PREWARM_FRAME_USEC) -> void:
	var entry: Dictionary = _idle_drop_queue[0]
	var npc_id: int = int(entry.identity.source_npc_id)
	if entry.has("document"):
		# A real kill or map change can evict this document between slices.
		# Never rebuild a stale job synchronously in the bind slice.
		if not is_same(PATCH523_DROPS._current_documents.get(str(npc_id)),entry.document) or entry.identity.source_input_identity != SOURCE_DEFINITIONS.identity():
			_idle_drop_queue.pop_front()
			return
	elif PATCH523_DROPS.membership_cached(npc_id):
		_idle_drop_queue.pop_front()
		return
	if entry.items == null:
		var lookup_started := FRAME_HITCH.now()
		entry.items = PATCH523_DROPS.drop_item_ids(npc_id)
		FRAME_HITCH.detail("drop.idle_ids", lookup_started)
		return
	var items: Array = entry.items
	if int(entry.index) < items.size():
		# A crafting book's GachaCraft graph (~8 MB) is built and walked over
		# several units (warm_item_step) before its entry is read.
		if not IDLE_DROPS.item(entry, int(items[int(entry.index)]), budget_usec): return
		entry.index = int(entry.index) + 1
		FRAME_HITCH.count("drop.idle_items")
		return
	if not entry.has("document"):
		if not IDLE_DROPS.assemble(entry): _idle_drop_queue.pop_front()
		return
	var loot_catalog: Variant = world.get("loot_catalog") if world != null else null
	if loot_catalog is Dictionary and not entry.has("indexed") and IDLE_DROPS.prime_catalog(loot_catalog):
		entry["indexed"] = true
		return
	_idle_drop_queue.pop_front()
	if not loot_catalog is Dictionary: return
	var prefs: Variant = world.get("ui_preferences")
	var clock_minutes: int = int(prefs.get("patch523_source_clock_offset_minutes",540)) if prefs is Dictionary else 540
	var groups: Dictionary = IDLE_DROPS.finish(entry, loot_catalog, clock_minutes)
	if PATCH523_DROPS.membership_cached(npc_id): FRAME_HITCH.count("drop.idle_warmed")
	for group: Variant in groups.values():
		if group is Dictionary and not group.get("retired_label", false): _queue_idle_ground(int(group.get("item_class_id", -1)))

func _idle_ground_unit() -> void:
	var item_id: int = _idle_ground_queue.pop_front()
	var bank: GDScript = preload("res://scripts/resources/current523_source_bank.gd")
	var selection: GDScript = preload("res://scripts/resources/current523_source_ground_selection.gd")
	if _idle_ground_context.is_empty():
		var player: Variant = world.get("player") if world != null else null
		if is_instance_valid(player) and player.get("source_visual_context") is Dictionary: _idle_ground_context = player.get("source_visual_context").duplicate(true)
		var tables: Array[String] = ["ItemClass"]
		if not bank.source_tables(_idle_ground_context, tables).get("ok", false):
			_idle_ground_queue.clear()
			_idle_ground_context = {}
			return
	var row: Dictionary = bank.table_row("ItemClass", item_id)
	if not row.is_empty() and selection.select(row, _idle_ground_context).get("ok", false): FRAME_HITCH.count("ground.idle_selected")

## The NPC record one monster kind spawns with, through the actor's own
## projection path (records -> patch523 admission -> source port ->
## bindings), or {} with the reason counted in `stats`.
func _kind_npc_record(name: String, map_id: String, host_map: String, stats: Dictionary) -> Dictionary:
	var base: Dictionary = record_of(name)
	if base.is_empty(): stats.no_record += 1; return {}
	var resolved: Dictionary = _patch523_resolved_admission(base)
	if not resolved.get("ok", false): stats.refused += 1; return {}
	var record: Dictionary = SOURCE_M_PORT.apply(resolved.record, map_id)
	if record.is_empty(): stats.unported += 1; return {}
	var bound: Dictionary = preload("res://scripts/monsters/base508_monster_bindings.gd").apply(record, host_map)
	var npc_id: int = int(bound.get("source_m_npc_id", -1))
	if npc_id < 0: stats.no_npc += 1; return {}
	return bound

## Kinds projected since this map was entered (reset by configure()).
var _preadmit_done: Dictionary = {}
## Their projected actor records (drop membership warm-up input).
var _preadmit_records: Dictionary = {}
## Map entered outside a loading screen: kinds are admitted a few per frame.
var _preadmit_in_play: bool = false
const PREADMIT_FRAME_USEC: int = 4000

## True while a loading screen covers the game (boot Loading or a map/dungeon
## transition overlay; both pause the tree).
func _loading_shown() -> bool:
	if not is_inside_tree(): return false
	var tree: SceneTree = get_tree()
	if _cover_hidden(tree): return false
	return tree.paused and (tree.get_first_node_in_group("twilight_loading") != null or tree.get_first_node_in_group("twilight_dungeon_loading") != null)

## A transition run without its cover (world._run_teleport_preparation: the
## 523 map teleport and same-Land jumps) keeps the departing view on screen
## while the tree is paused; nothing hides that frame. Loading-screen work
## there (boss bodies up to BOSS_PREWARM_LOADING_USEC, drop memberships up to
## DROP_PREWARM_LOADING_USEC) froze the arrival frame itself: phone 523.1250
## boss.prewarm_entry 1.2-1.8 s inside 6.6-9.5 s teleport frames. Such an
## entry is treated as entered in play: the kinds follow over frames by the
## per-frame budget after the destination is shown, the boss bodies are
## queued (one step every BOSS_PREWARM_FRAME_STRIDE frames), and the first
## kill of a kind builds its drop membership as before the warm-up existed.
func _cover_hidden(tree: SceneTree) -> bool:
	if tree.get_first_node_in_group("twilight_loading") != null: return false
	var cover: Node = tree.get_first_node_in_group("twilight_dungeon_loading")
	return cover is CanvasItem and not (cover as CanvasItem).visible

## A same-Land jump being prepared (world.prepare_map_point). Under a shown
## cover the destination's kinds are admitted now, as before; without one the
## admission is left to play after the jump (see _cover_hidden). Returns true
## when it was left to play.
func defer_jump_entry_work() -> bool:
	if not is_inside_tree() or not _cover_hidden(get_tree()): return false
	_preadmit_in_play = true
	return true

## Boss bodies prepared at map entry (boss_body_prewarm.gd). Under a loading
## screen the nearest bosses are built within BOSS_PREWARM_LOADING_USEC; the
## others (and every boss of a map entered in play) are queued and take one
## step every BOSS_PREWARM_FRAME_STRIDE frames in play, where only work that
## stays off the main thread is done (cooked index, background SP2 loader).
const BOSS_PREWARM = preload("res://scripts/monsters/boss_body_prewarm.gd")
const BODY_SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const BODY_STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const BOSS_PREWARM_MAX: int = 8
const BOSS_PREWARM_LOADING_USEC: int = 1500000
const BOSS_PREWARM_FRAME_STRIDE: int = 4
var _boss_prewarm_queue: Array[Dictionary] = []
var _boss_prewarm_done: Dictionary = {}
var last_boss_prewarm: Dictionary = {}
## Kind -> bound NPC record resolved on this entry (pre-admission), reused by
## the boss requests instead of resolving the same kind twice.
var _kind_bound: Dictionary = {}
## Session memo of finished warm-ups: [sprite, record hash] -> final state.
## Re-entering a map used to run each boss's visual selection again only for
## boss_body_prewarm to answer "known" (its results cache is keyed by the
## selection). Cleared whenever that results cache is empty (reset).
static var _boss_warm_memo: Dictionary = {}
const BOSS_WARM_FINAL: Array[String] = ["cooked", "bank", "no_sprite"]

static func _boss_memo_key(request: Dictionary) -> String:
	return var_to_str([int(request.sprite), (request.context as Dictionary).hash()])

static func _boss_memo_state(request: Dictionary) -> String:
	if BOSS_PREWARM.results.is_empty(): _boss_warm_memo.clear()
	return str(_boss_warm_memo.get(_boss_memo_key(request), ""))

static func _boss_memo_keep(request: Dictionary, state: String) -> void:
	if not state in BOSS_WARM_FINAL and not state.begins_with("failed:"): return
	while _boss_warm_memo.size() >= BOSS_PREWARM.RESULTS_MAX: _boss_warm_memo.erase(_boss_warm_memo.keys()[0])
	_boss_warm_memo[_boss_memo_key(request)] = state

## Bound records of boss kinds kept across map entries: resolving one
## (admission, source port, bindings) cost ~70 ms per boss kind on a PC
## (8 boss kinds: boss.requests 546 ms of a 915 ms teleport frame), on every
## entry. Reused only while the kind's base record is unchanged. The record
## is only the warm-up request; a boss spawn resolves its own record.
const BOSS_KIND_CACHE_MAX: int = 128
static var _boss_kind_cache: Dictionary = {}

func _boss_kind_record(name: String, map_id: String, host_map: String, stats: Dictionary) -> Dictionary:
	var key: String = var_to_str([map_id, host_map, name])
	var base_hash: int = record_of(name).hash()
	var cached: Variant = _boss_kind_cache.get(key)
	if cached is Dictionary and int(cached.base) == base_hash: return cached.bound
	var bound: Dictionary = _kind_npc_record(name, map_id, host_map, stats)
	if bound.is_empty(): return bound
	_boss_kind_cache.erase(key)
	while _boss_kind_cache.size() >= BOSS_KIND_CACHE_MAX: _boss_kind_cache.erase(_boss_kind_cache.keys()[0])
	_boss_kind_cache[key] = {"base": base_hash, "bound": bound}
	return bound

## Boss regions whose boss is alive in a slot now: its spawn (in configure,
## the same frame) already built and holds that body.
func _live_boss_regions() -> Array:
	var live: Array = []
	for slot: Dictionary in slots:
		var monster: Variant = slot.get("monster")
		if str(slot.region.get("mode", "normal")) == "boss" and is_instance_valid(monster) and not monster.dead: live.append(slot.region)
	return live

## Walkless bodies (current523_source_bank_selection WALK_FROM_IDLE_STATUS:
## 딥 플라워, 폭탄 꽃, 텐타클, chests ...) are drawn since 2026-12-06; a cooked
## pack older than the 2026-12-09 cook filter lacks them, and then a PC (never
## the phone game pack) builds them from the original bank; a
## single budgeted spawn attempt of one measured 58 ms (median) to 1.3 s on a
## PC. Like boss bodies they are prepared under the loading screen, after the
## bosses and within the same request cap. sprite -> bool, per session.
const WALKLESS_MEMO_MAX: int = 512
static var _walkless_memo: Dictionary = {}

static func _walkless_raw_body(sprite: int, bound: Dictionary) -> bool:
	if _walkless_memo.has(sprite): return bool(_walkless_memo[sprite])
	var selected: Dictionary = BODY_SELECTION.cook_selection(sprite, bound)
	if not selected.get("ok", false): return false # tables not ready: ask again later
	var walkless: bool = str(selected.get("core_role_status", "")).contains(BODY_SELECTION.WALK_FROM_IDLE_STATUS) \
		and (not BODY_STORE.available() or BODY_STORE.lookup(selected).is_empty())
	if _walkless_memo.size() >= WALKLESS_MEMO_MAX: _walkless_memo.clear()
	_walkless_memo[sprite] = walkless
	return walkless

## The classes a boss or hidden monster of this region turns into
## (npc_second_form523): their bodies are prepared in play too, so a change
## does not build one in its own frame.
func _later_forms(region: Dictionary) -> Array:
	var out: Array = []
	if not region.has("source_m_key") or not _director_kept(region): return out
	var current: String = str(region.source_m_key)
	for _step: int in FORMS.MAX_CHAIN:
		var form: int = FORMS.next_form(FORMS.npc_of(current))
		if form == 0: break
		current = FORMS.form_key(current, form)
		if not _form_ready(region, current): break
		out.append(current)
	return out

## {sprite, context, distance, boss} per boss body of this field, nearest
## first, then the field's walkless bodies (_walkless_raw_body), nearest first.
func _boss_body_requests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if field == null or world == null: return out
	var map_id: String = str(field.data.map_id)
	var host_map: String = preload("res://scripts/monster.gd").spawn_host_map_id(world)
	var player: Variant = world.get("player")
	var origin: Vector2 = (player as Node2D).global_position if player is Node2D else Vector2.INF
	var stats: Dictionary = {"no_record":0,"refused":0,"unported":0,"no_npc":0}
	var seen: Dictionary = {}
	var started: int = FRAME_HITCH.now()
	var live: Array = _live_boss_regions()
	for region: Dictionary in field.data["monster_spawn"]:
		var boss: bool = str(region.get("mode","normal")) == "boss"
		var standing: bool = boss and live.any(func(other: Variant) -> bool: return is_same(other, region))
		var distance: float = INF
		var r: Variant = region.get("rect")
		if origin.is_finite() and r is Array and (r as Array).size() == 4:
			distance = Rect2(float(r[0]),float(r[1]),float(r[2]),float(r[3])).get_center().distance_to(origin)
		var later: Array = _later_forms(region)
		for name_value: Variant in later if standing else region.get("monster_types", []) + later:
			if seen.has(str(name_value)): continue
			# Other kinds only from this entry's pre-admitted records (no new
			# record resolution for them).
			var after: bool = later.has(name_value)
			if not boss and not after and not _kind_bound.has(str(name_value)): continue
			seen[str(name_value)] = true
			var bound: Dictionary = _kind_bound[str(name_value)] if _kind_bound.has(str(name_value)) else _boss_kind_record(str(name_value), map_id, host_map, stats)
			var sprite: int = int(bound.get("source_m_sprite_id", -1)) if not bound.is_empty() else -1
			if sprite < 0 or _boss_prewarm_done.has(sprite): continue
			if not boss and not after and not _walkless_raw_body(sprite, bound): continue
			var request: Dictionary = {"sprite":sprite, "context":bound, "distance":distance, "boss":boss and not after, "later":after}
			if not _boss_memo_state(request).is_empty():
				_boss_prewarm_done[sprite] = true
				continue
			out.append(request)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance) if bool(a.boss) == bool(b.boss) else bool(a.boss))
	if out.size() > BOSS_PREWARM_MAX: out.resize(BOSS_PREWARM_MAX)
	FRAME_HITCH.detail("boss.requests", started)
	return out

## Under a loading screen only the first call of a map entry builds bodies
## (the BOSS_PREWARM_MAX nearest). The map entry asks twice under the same
## loading screen (configure, then World.loading_readiness); the second call
## built the next eight bodies too (~0.8 s more Loading on PC). Every later
## request of the entry joins the in-play queue (one bounded step every
## BOSS_PREWARM_FRAME_STRIDE frames), so all bosses are still prepared.
var _boss_loading_prewarmed: bool = false
func _prewarm_boss_bodies(in_play: bool) -> Dictionary:
	var summary: Dictionary = {"requested":0,"cooked":0,"bank":0,"queued":0,"other":0}
	var started: int = FRAME_HITCH.now()
	var queue_only: bool = in_play or _boss_loading_prewarmed
	if not in_play: _boss_loading_prewarmed = true
	for request: Dictionary in _boss_body_requests():
		summary.requested += 1
		# A later form is needed only after its first is beaten: never under the
		# loading screen, so it adds nothing to a map entry.
		if queue_only or bool(request.get("later", false)) or FRAME_HITCH.now() - started >= BOSS_PREWARM_LOADING_USEC:
			_boss_prewarm_done[int(request.sprite)] = true
			_boss_prewarm_queue.append(request)
			summary.queued += 1
			continue
		var state: String = BOSS_PREWARM.warm(int(request.sprite), request.context, false)
		_boss_memo_keep(request, state)
		# Original tables not ready yet (early boot): a later call asks again.
		if state != "selection_unavailable": _boss_prewarm_done[int(request.sprite)] = true
		if state in ["cooked", "bank"]: summary[state] += 1
		else: summary.other += 1
	if not in_play: summary["marks"] = _prewarm_boss_marks(started)
	FRAME_HITCH.detail("boss.prewarm_entry", started)
	last_boss_prewarm = summary
	return summary

## The overhead mark of each rank among this map's bosses, under the same
## loading screen and time limit as their bodies: assembling one was the
## largest part of the frame a boss appeared in.
func _prewarm_boss_marks(started: int) -> int:
	if world == null or field == null or not world.has_method("prewarm_boss_overhead"): return 0
	var built: int = 0
	var seen: Dictionary = {}
	var map_id: String = str(field.data.map_id)
	var host_map: String = preload("res://scripts/monster.gd").spawn_host_map_id(world)
	for region: Dictionary in field.data["monster_spawn"]:
		if str(region.get("mode","normal")) != "boss": continue
		for name_value: Variant in region.get("monster_types", []):
			if FRAME_HITCH.now() - started >= BOSS_PREWARM_LOADING_USEC: return built
			# Only kinds this entry already resolved; no new record resolution.
			var kept: Variant = _boss_kind_cache.get(var_to_str([map_id, host_map, str(name_value)]))
			var bound: Dictionary = _kind_bound[str(name_value)] if _kind_bound.has(str(name_value)) else (kept as Dictionary).get("bound", {}) if kept is Dictionary else {}
			var npc: int = int(bound.get("source_m_npc_id", bound.get("source_npc_id", -1)))
			if npc < 0 or seen.has(npc): continue
			seen[npc] = true
			if world.prewarm_boss_overhead(npc): built += 1
	return built

## One step of map-entry work left for play (kinds, then boss bodies).
func _entry_work_step() -> void:
	if _preadmit_in_play:
		var stats: Dictionary = _preadmit_active_kinds(Vector2.INF, PREADMIT_FRAME_USEC)
		if not bool(stats.get("more", false)):
			_preadmit_in_play = false
			_prewarm_boss_bodies(true)
		return
	if _boss_prewarm_queue.is_empty() or Engine.get_process_frames() % BOSS_PREWARM_FRAME_STRIDE != 0: return
	var request: Dictionary = _boss_prewarm_queue[0]
	var state: String = BOSS_PREWARM.warm(int(request.sprite), request.context, true)
	_boss_memo_keep(request, state)
	if state != "deferred": _boss_prewarm_queue.pop_front()

func _source_visible(point:Vector2) -> bool:
	var camera:Camera2D=world.player.camera
	var extent:Vector2=get_viewport().get_visible_rect().size/camera.zoom
	return Rect2(camera.get_screen_center_position()-extent*.5,extent).grow(48.0).has_point(point)

func _zone_active(region: Dictionary) -> bool:
	if region.has("source_game_id") or region.has("local_habitat"):
		var r:Array=region.rect
		return Rect2(r[0],r[1],r[2],r[3]).grow(1600.0).has_point(world.player.global_position)
	if str(region.get("mode","normal")) != "dense": return true
	var a: Array = region.rect
	var center := Vector2(float(a[0])+float(a[2])*.5,float(a[1])+float(a[3])*.5)
	return center.distance_to(world.player.global_position) <= float(region.get("activation_distance",1900.))

func _spawn_point(region: Dictionary) -> Vector2:
	var radius: float = float(region.get("spawn_radius",0))
	var a: Array = region.rect
	var center := Vector2(float(a[0])+float(a[2])*.5,float(a[1])+float(a[3])*.5)
	var spacing: float = float(region.get("min_spacing",28.))
	# Dense hotspots need more attempts near capacity, without reducing the
	# authored population target or weakening collision/spacing constraints.
	var attempts: int = 160 if str(region.get("mode", "normal")) == "dense" else 64
	for attempt: int in range(attempts):
		var p: Vector2 = preload("res://scripts/maps/source_map_spawns.gd").sample_spawn(field,region,world.rng) if region.has("source_sampling") else field.sample_spawn(str(region.id),world.rng)
		if not p.is_finite(): return Vector2.INF
		if (region.has("source_game_id") or region.has("local_habitat")) and not preload("res://scripts/maps/source_map_spawns.gd").floor_allowed(field,p):continue
		if radius > 0. and p.distance_to(center) > radius: continue
		var clear: bool = true
		for slot: Dictionary in slots:
			var monster: TwilightMonster = slot.monster as TwilightMonster if is_instance_valid(slot.monster) else null
			if is_instance_valid(monster) and not monster.dead and monster.global_position.distance_squared_to(p)<spacing*spacing:
				clear = false
				break
		if clear: return p
	return Vector2.INF

## Hard cap on actor builds, enforced where every spawn path ends (all
## callers, subclasses and retry queues reach this function). The per-path
## respawn tokens above still apply; this catches any path that bypasses them:
## 2026-11-16 523.541 still built ~5 actors per second at ~105 ms each
## (spawn.total 527 ms x 5) after the first fill. Bosses are never capped.
const BUILDS_PER_SECOND: float = 1.5
const BUILD_BURST: float = 3.0
var _build_tokens: float = BUILD_BURST
var _build_clock_usec: int = -1

func _take_build_token(slot: Dictionary) -> bool:
	if str(slot.region.get("mode","normal")) == "boss" or _fill_remaining > 0.0: return true
	# One build per kill, spread by _drain_instant.
	if slot.get("instant_due") == true: return true
	var now: int = Time.get_ticks_usec()
	if _build_clock_usec >= 0: _build_tokens = minf(BUILD_BURST, _build_tokens + float(now - _build_clock_usec) / 1000000.0 * BUILDS_PER_SECOND)
	_build_clock_usec = now
	if _build_tokens < 1.0: return false
	_build_tokens -= 1.0
	return true

func _spawn_slot(slot: Dictionary) -> void:
	# A source-bank retry from a previous life can still reach this method
	# independently of the wake sweep. Only the queue owner may admit the slot.
	if pending_spawn_ids.has(int(slot.get("slot_id",-1))): return
	var occupant: Variant = slot.get("monster")
	if not (is_instance_valid(occupant) and not occupant.dead) and not _take_build_token(slot):
		# Not a failed search: try again shortly, no failure backoff.
		slot.remaining = maxf(float(slot.get("remaining", 0.0)), 0.5)
		FRAME_HITCH.count("spawn.rate_capped")
		return
	var started: int = FRAME_HITCH.now()
	# One spawn reads the 523 definition selection once (patch523_spawn_policy).
	SPAWN_POLICY.begin_settings_scope()
	_spawn_slot_measured(slot)
	SPAWN_POLICY.end_settings_scope()
	FRAME_HITCH.detail("spawn.total", started)

func _spawn_slot_measured(slot: Dictionary) -> void:
	# A repeated wake/spawn request must not orphan a live actor when the slot
	# is reassigned. Dead or freed actors may still be replaced normally.
	var occupant: Variant = slot.get("monster")
	if is_instance_valid(occupant) and not occupant.dead: return
	var region: Dictionary = slot.region
	# A scheduled original pack spawns only inside its weekly open window
	# (current523_source_spawns.weekly_schedule); check again when it opens
	# (at most a minute later, so a changed clock is followed).
	if region.has("source_open_windows"):
		var wait: int = SOURCE_SPAWNS.seconds_until_open(region.source_open_windows, int(Time.get_unix_time_from_system()))
		if wait != 0:
			slot.remaining = 60.0 if wait < 0 else clampf(float(wait), 1.0, 60.0)
			return
	# A hidden monster's return is kept with the boss timers.
	if region.has("hidden_monster") and boss_director.states.has(boss_director.key(str(field.data.map_id), region)) and not boss_director.can_spawn(str(field.data.map_id), region):
		slot.remaining = clampf(float(boss_director.state_for(str(field.data.map_id), region).ready_at) - Time.get_unix_time_from_system(), 1.0, 60.0)
		return
	var boss: bool = str(region.get("mode","normal")) == "boss"
	if boss:
		var early_hold: String = _patch523_boss_hold(region, slot)
		if not early_hold.is_empty():
			slot.patch523_spawn_hold = early_hold
			slot.remaining = INF
			return
	var boss_key: String = boss_director.key(str(field.data.map_id), region) if boss else ""
	var prior_boss: Dictionary = boss_director.states.get(boss_key, {}).duplicate(true) if boss else {}
	var had_boss: bool = boss and boss_director.states.has(boss_key)
	if boss:
		var identity: String = boss_director.key(str(field.data.map_id),region)
		for other: Dictionary in _boss_slots():
			var live: Variant = other.get("monster")
			if is_instance_valid(live) and not live.dead and boss_director.key(str(field.data.map_id),other.region) == identity:
				return
	if boss and not boss_director.can_spawn(str(field.data.map_id),region): return
	var fell: Vector2 = slot.get("form_at", Vector2.INF)
	var p: Vector2 = fell if fell.is_finite() and field.walkable(fell) and not field.is_safe(fell) else _spawn_point(region)
	if not p.is_finite():
		slot.search_failed = true
		return
	if not fell.is_finite() and bool(slot.get("has_spawned",false)) and region.has("respawn_on_screen") and not bool(region.respawn_on_screen) and _source_visible(p):
		slot.remaining=3.0
		slot.in_view_wait=true
		return
	var names: Array = _slot_kinds(slot)
	var name_value: String = str(names[int(slot.index)%names.size()])
	var weights: Array = region.get("weights",[])
	if weights.size() == names.size():
		var total: float = 0.
		for weight: Variant in weights: total += maxf(0.,float(weight))
		var choice: float = world.rng.randf()*total
		for i: int in range(names.size()):
			choice -= maxf(0.,float(weights[i]))
			if choice <= 0.: name_value = str(names[i]); break
	var record: Dictionary = _kept_admission(slot, name_value)
	if record.is_empty():
		# The boss hold check above resolved this kind for this very spawn.
		var held: Dictionary = _hold_admitted if boss and _hold_admitted.get("name") == name_value and is_same(_hold_admitted.get("base"), record_of(name_value)) else {}
		_hold_admitted = {}
		var resolved: Dictionary = held.resolved if not held.is_empty() else _patch523_resolved_admission(record_of(name_value))
		if not resolved.ok:
			if boss:
				if had_boss: boss_director.states[boss_key] = prior_boss
				else: boss_director.states.erase(boss_key)
			slot.patch523_spawn_hold = resolved.reason
			slot.remaining = INF
			return
		record = held.ported if not held.is_empty() else SOURCE_M_PORT.apply(resolved.record, str(field.data.map_id))
		if record.is_empty():
			if resolved.applied:
				if boss:
					if had_boss: boss_director.states[boss_key] = prior_boss
					else: boss_director.states.erase(boss_key)
				slot.patch523_spawn_hold = "patch523_original_pixels_not_ready"
				slot.remaining = INF
				return
			push_error("Unknown field monster: "+name_value)
			return
		var admission: Dictionary = preload("res://scripts/monsters/patch523_spawn_policy.gd").admit(record, str(field.data.map_id))
		if not admission.ok:
			if boss:
				if had_boss: boss_director.states[boss_key] = prior_boss
				else: boss_director.states.erase(boss_key)
			slot.patch523_spawn_hold = admission.reason
			slot.remaining = INF # Immutable session pack: hold, without inventing a respawn period.
			return
		record = admission.record
		_keep_admission(slot, name_value, record)
	if region.has("source_game_id"):
		record=record.duplicate(true)
		record["ai"]={"aggressive":str(record.get("source_raw_fields",{}).get("agro","0"))=="1"}
	var variant: Dictionary = region.get("variants",{}).get(name_value,{})
	if not SOURCE_M_PORT.native(record) and not variant.is_empty():
		record = record.duplicate(true)
		var ratio: float = clampf(float(variant.get("level",record.get("lv",1)))/maxf(1.,float(record.get("lv",1))),.6,2.2)
		record["lv"] = int(variant.get("level",record.get("lv",1)))
		record["hp"] = int(float(record.get("hp",100))*ratio)
		record["atk"] = int(float(record.get("atk",10))*sqrt(ratio))
	# The authored regional level range is for this spawn instance only. Never
	# mutate a species' shared DB record or silently rescale its base HP/drops.
	var level_range: Array = region.get("level", [])
	# Renewed rosters retain catalog levels; their historical broad range
	# is not an implicit species override. Explicit variants and legacy
	# layouts still enforce the authored regional range on a copy.
	if not SOURCE_M_PORT.native(record) and level_range.size() == 2 and (variant.has("level") or not field.data.has("spawn_layout_revision")):
		var local_level: int = clampi(int(record.get("lv", 1)), int(level_range[0]), int(level_range[1]))
		if local_level != int(record.get("lv", 1)):
			record = record.duplicate(true)
			record["lv"] = local_level
	# A node queued by combat/map cleanup can still receive its last physics
	# callback before deletion. Never cast a stale pool entry to a live actor.
	var monster: TwilightMonster = null
	while not available.is_empty():
		var candidate: Variant = available.pop_back()
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion(): continue
		available_since.erase(candidate.get_instance_id())
		monster = candidate as TwilightMonster
		break
	if monster == null: monster = world.MONSTER_SCENE.instantiate()
	# Place the actor before it (re)enters the physics space. Monsters are
	# kinematic bodies: moving one after it is registered is simulated as motion
	# from its old transform, so its broadphase box sweeps from the origin (new
	# instance) or the previous map (pooled) to its spawn. With ~360 Aden actors
	# that one step produced ~350,000 collision pairs and stalled for minutes.
	monster.position = world.monsters_root.to_local(p)
	if monster.get_parent() != null: monster.reparent(world.monsters_root,false)
	else: world.monsters_root.add_child(monster)
	monster.global_position = p
	# A pooled body has been kinematic before, so the move above is applied at
	# the next step as motion from its previous life (Node.reparent() is a no-op
	# under the same parent). Teleport it at the server instead.
	teleport_body(monster, p)
	# A pooled actor may carry the last map's source override. Restore that
	# before setup writes this life/record's normal animation collision shape.
	preload("res://scripts/maps/source_body_profile.gd").apply(monster,false)
	var setup_started: int = FRAME_HITCH.now()
	var setup_ok: bool = monster.setup(record,world.player,world,null if SOURCE_M_PORT.native(record) else world._monster_texture(record))
	FRAME_HITCH.detail("spawn.setup", setup_started)
	if not setup_ok:
		if boss:
			if had_boss: boss_director.states[boss_key] = prior_boss
			else: boss_director.states.erase(boss_key)
		slot.patch523_spawn_hold = monster.get_meta("patch523_spawn_hold", "source_setup_rejected")
		slot.remaining = INF
		return
	# A hidden monster's last form can be an original boss of its own.
	var form_boss: bool = not boss and slot.has("form") and SOURCE_SPAWNS.ui_boss(monster.source_m_npc_id)
	monster.field_boss_presentation = boss or form_boss
	if boss or form_boss: FRAME_HITCH.count_untrailed("boss.appeared.%d" % monster.source_m_npc_id)
	DUNGEON_BOSS.apply(monster, int(field.data.get("source_land_id", -1)), region, boss or form_boss, slot.has("form") and region.has("hidden_monster"))
	monster.apply_hunt_balance()
	if (boss or form_boss) and not monster.is_boss: monster._attach_boss_overhead()
	# A fixed boss without its own drop rows rolls its declared substitute's
	# (current523_source_spawns.STATIONARY_BOSSES, TWILIGHT approximation).
	if boss and region.has("boss_drop_npc_id"):
		monster.loot_source_identity = PATCH523_DROPS.substitute_identity(monster.loot_source_identity, int(region.boss_drop_npc_id))
	_queue_spawned_drop(monster.loot_source_identity)
	# setup/_setup_animation writes collision_radius and collision_offset.
	# Apply the source foot LAST so monsters and the player really use 4px.
	preload("res://scripts/maps/source_body_profile.gd").apply(monster,field is RemakePlayableField)
	monster.attack_cooldown = world.rng.randf_range(0.,monster.attack_interval*.7)
	if not monster.died.is_connected(world._on_monster_died): monster.died.connect(world._on_monster_died)
	if not monster.player_hit.is_connected(world._on_player_hit): monster.player_hit.connect(world._on_player_hit)
	if not monster.selected.is_connected(world._select_monster): monster.selected.connect(world._select_monster)
	if not SOURCE_M_PORT.native(record) and variant.has("name"):
		monster.monster_name = str(variant.name)
		monster.name_label.text = "Lv.%d %s" % [monster.monster_level,monster.monster_name]
	monster.name_label.add_theme_font_size_override("font_size",17)
	monster.name_label.add_theme_color_override("font_color",Color("fff0cc"))
	monster.home_position = p
	monster.spawn_region_id = str(region.id)
	monster.roaming_radius = float(region.get("roaming_radius",120))
	monster.collision_mask = 4
	monster.set_meta("field_slot",int(slot.slot_id))
	monster.set_meta("population_generation",generation)
	monster.set_meta("summoned",false)
	monster.set_meta("source_game_id",str(region.get("source_game_id","")))
	monster.set_meta("source_spawn_key",str(region.get("source_key","")))
	slot.monster = monster
	slot.erase("form_at")
	slot.has_spawned=true
	slot.remaining = 0.
	if _keeps_life(region):
		var state: Dictionary = boss_director.state_for(str(field.data.map_id),region)
		var position: Array = state.position
		var home: Array = state.get("home",[])
		if home.size()==2:
			var saved_home := Vector2(float(home[0]),float(home[1]))
			# A 523 source boss region may carry no world `rect` (2026-11-19
			# 523.637: "Invalid access to 'rect'" on every boss spawn, which
			# aborted the spawn half way). Without one the saved home is not
			# checked or restored; the boss keeps the home it was just given.
			var rect: Variant = region.get("rect")
			var boxed: bool = rect is Array and (rect as Array).size() == 4
			var box := Rect2(float(rect[0]),float(rect[1]),float(rect[2]),float(rect[3])) if boxed else Rect2()
			if boxed and box.has_point(saved_home) and field.spawn_contains(region,saved_home) and field.walkable(saved_home) and field.point_clear(saved_home) and not field.is_safe(saved_home): monster.home_position = saved_home
		if position.size()==2:
			var saved := Vector2(float(position[0]),float(position[1]))
			if destination_allowed(monster,saved) and field.walkable(saved) and field.point_clear(saved) and not field.is_safe(saved) and saved.distance_to(monster.home_position)<float(monster.ai.get("leash_distance",820.)):
				monster.global_position = saved
				# The body is already in the physics space; a kinematic body moved
				# there is simulated as motion from p, sweeping its broadphase box
				# (the 2026-10-30 Aden stall). Re-register it at the restored point.
				teleport_body(monster, saved)
		restore_boss_hp(monster,state)
		boss_director.capture(str(field.data.map_id),region,monster)
	_update_activity(monster)

## A life whose HP and place are saved: a boss, or the boss a hidden monster or
## a 보스 소환석 has turned into (its slot is no boss slot; the first form is
## not kept).
func _keeps_life(region: Dictionary) -> bool:
	if str(region.get("mode","normal")) == "boss": return true
	return region.has("hidden_monster") and boss_director.form_of(str(field.data.map_id), region) > 0

func _hidden_slots() -> Array[Dictionary]:
	if _hidden_slot_count != slots.size():
		_hidden_slot_rows = slots.filter(func(slot: Dictionary) -> bool: return slot.region.has("hidden_monster") and str(slot.region.get("mode","normal")) != "boss")
		_hidden_slot_count = slots.size()
	return _hidden_slot_rows
var _hidden_slot_rows: Array[Dictionary] = []
var _hidden_slot_count: int = -1

## The boss slots of `slots` (its regions keep their mode for a whole visit).
var _boss_slot_rows: Array[Dictionary] = []
var _boss_slot_count: int = -1

func _boss_slots() -> Array[Dictionary]:
	if _boss_slot_count != slots.size():
		_boss_slot_rows = slots.filter(func(slot: Dictionary) -> bool: return str(slot.region.get("mode","normal")) == "boss")
		_boss_slot_count = slots.size()
	return _boss_slot_rows

## A hunting spot slot respawns one kind again and again within one visit. Its
## record passed the original admission at its first life; the same definition
## selection gives the same answer, so later lives reuse that record (monster
## setup still runs its own admission). Slots are rebuilt by configure().
## A boss slot is the same case: one authored encounter, life after life.
func _admission_key(name_value: String) -> Array:
	var policy: Dictionary = SPAWN_POLICY.settings()
	return [name_value, policy.get("enabled"), policy.get("root"), policy.get("sha"), SOURCE_DEFINITIONS.cache_generation()]

func _kept_admission(slot: Dictionary, name_value: String) -> Dictionary:
	var kept: Dictionary = slot.get("admission_kept", {})
	return kept.record if not kept.is_empty() and is_same(kept.base, record_of(name_value)) and kept.key == _admission_key(name_value) else {}

func _keep_admission(slot: Dictionary, name_value: String, record: Dictionary) -> void:
	if slot.region.has("hotspot") or str(slot.region.get("mode","normal")) == "boss": slot.admission_kept = {"key": _admission_key(name_value), "base": record_of(name_value), "record": record}

func _patch523_resolved_admission(record: Dictionary) -> Dictionary:
	var map_id: String = str(field.data.map_id)
	var incoming: Dictionary = SPAWN_POLICY.admit(record, map_id)
	if not incoming.ok or not SPAWN_POLICY.settings().enabled: return incoming
	var bound: Dictionary = SOURCE_M_PORT.BINDINGS.apply(record, map_id)
	if is_same(bound, record): return incoming
	return SPAWN_POLICY.admit(bound, map_id)

## What the hold check just admitted, for the admission step of the same
## synchronous spawn: {"name", "base", "resolved", "ported"}.
var _hold_admitted: Dictionary = {}

func _patch523_boss_hold(region: Dictionary, slot: Dictionary = {}) -> String:
	# A wholly held encounter must not initialize/migrate its boss clock, even
	# when delayed or no floor point exists. With mixed permitted variants the
	# existing region clock remains legitimate; later rejected choices roll back.
	var policy = preload("res://scripts/monsters/patch523_spawn_policy.gd")
	_hold_admitted = {}
	if not policy.settings().enabled: return ""
	var reason: String = ""
	for name_value: Variant in _slot_kinds(slot) if not slot.is_empty() else region.get("monster_types", []):
		# An earlier life of this slot passed with the same definitions, and one
		# permitted kind is all this check asks for.
		if not _kept_admission(slot, str(name_value)).is_empty(): return ""
		var decision: Dictionary = _patch523_resolved_admission(record_of(str(name_value)))
		if not decision.ok: reason = str(decision.reason); continue
		if not decision.applied: return ""
		var ported: Dictionary = SOURCE_M_PORT.apply(decision.record, str(field.data.map_id))
		if SOURCE_M_PORT.native(ported):
			_hold_admitted = {"name": str(name_value), "base": record_of(str(name_value)), "resolved": decision, "ported": ported}
			return ""
		reason = "patch523_original_pixels_not_ready"
	return reason

## Places a kinematic actor at point without simulating motion to it.
## Godot's 2D server applies a kinematic body's transform immediately only the
## first time it becomes kinematic; later transforms are integrated as motion,
## which sweeps the broadphase box across the map (the 2026-10-30 Aden stall).
## Re-entering kinematic mode restores that first placement for this body.
static func teleport_body(body: CollisionObject2D, point: Vector2) -> void:
	body.global_position = point
	var rid: RID = body.get_rid()
	if not rid.is_valid() or PhysicsServer2D.body_get_space(rid) == RID(): return
	PhysicsServer2D.body_set_mode(rid, PhysicsServer2D.BODY_MODE_STATIC)
	PhysicsServer2D.body_set_mode(rid, PhysicsServer2D.BODY_MODE_KINEMATIC)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, body.global_transform)

func destination_allowed(monster: CharacterBody2D, point: Vector2) -> bool:
	var id: int = int(monster.get_meta("field_slot",-1))
	if id < 0 or id >= slots.size(): return true
	var region: Dictionary = slots[id].region
	if region.has("source_game_id") or region.has("local_habitat"):
		return preload("res://scripts/maps/source_map_spawns.gd").floor_allowed(field,point) and point.distance_to(monster.home_position)<=float(monster.ai.get("leash_distance",1050.0))
	if field is RemakePlayableField:
		return (field as RemakePlayableField).remake_region_contains(str(region.id),point)
	var patrol: Dictionary = region.get("patrol_region",{})
	return patrol.is_empty() or field.REGION_GEOMETRY.contains(patrol,point)

func release(monster: CharacterBody2D) -> void:
	var id: int = int(monster.get_meta("field_slot",-1))
	if id<0 or id>=slots.size() or slots[id].monster!=monster: return
	var slot: Dictionary = slots[id]
	slot.monster = null
	if monster.dead and _change_form(slot, monster): return
	slot.erase("form")
	if monster.dead and slot.region.has("hidden_monster"): boss_director.died(str(field.data.map_id), slot.region)
	slot.remaining = 0.0 if str(slot.region.get("mode","normal"))=="boss" else float(slot.region.respawn_time)
	if slot.region.has("source_respawn_seconds"):
		var delay:Array=slot.region.source_respawn_seconds
		slot.remaining=float(world.rng.randi_range(int(delay[0]),maxi(int(delay[0]),int(delay[1])-1)))
	if monster.dead and slot.region.has(ALBINO_LAB.MARK):
		_clear_summons(monster.get_instance_id())
		ALBINO_LAB.beaten(self, slot)
		return
	# A day/night kind (source_night_key) is always open, so it returns like any
	# other field's; a pack with real hours keeps the delay drawn above.
	if str(slot.region.get("mode","normal"))=="boss":
		boss_director.died(str(field.data.map_id),slot.region)
		if monster.dead: GIRTAS.boss_died(world, slot.region)
		if slot.region.has(SUMMONED_BOSS.MARK): SUMMONED_BOSS.over(self, slot)
		_clear_summons(monster.get_instance_id())
	elif monster.dead and not slot.region.has("hidden_monster") and not monster.shows_boss_marker() and not monster.get_meta("summoned",false) \
			and str(slot.region.get("mode","normal")) in ["normal","dense"] \
			and (not slot.region.has("source_open_windows") or slot.region.has("source_night_key") or slot.region.has("hotspot")) and float(slot.remaining) > 0.0 and is_finite(float(slot.remaining)) \
			and not _active_elf_clear():
		# Keep the source delay draw above in the same RNG position as before.
		if slot.region.has("hotspot"):
			_queue_instant(slot, 0.0)
			return
		slot.remaining = HUNT_RESPAWN_SECONDS
		pending_spawn_ids[id] = true
		_hunt_due[_hunt_tail] = {"at":_hunt_clock + HUNT_RESPAWN_SECONDS,"slot":slot}
		_hunt_tail += 1

## Takes away a live monster whose original body cannot be drawn and lets its
## slot place it again later. This is no death: no reward, no kill count and no
## boss timer; a boss keeps its saved life (HP, form) and a later form its form.
const PUT_AWAY_SECONDS: float = 60.0
func put_away(monster: CharacterBody2D) -> bool:
	var id: int = int(monster.get_meta("field_slot",-1))
	if field == null or monster.dead or int(monster.get_meta("population_generation",-1)) != generation: return false
	if id < 0 or id >= slots.size() or not is_same(slots[id].monster, monster): return false
	var slot: Dictionary = slots[id]
	if _keeps_life(slot.region):
		boss_director.capture(str(field.data.map_id), slot.region, monster)
		_clear_summons(monster.get_instance_id())
	slot.monster = null
	slot.remaining = PUT_AWAY_SECONDS
	if world.selected_monster == monster: world.selected_monster = null
	if world.auto_target == monster: world.auto_target = null
	monster.set_physics_process(false)
	monster.hide()
	# Freed, not pooled: whoever still holds it (an AI user) sees it is gone.
	monster.queue_free()
	FRAME_HITCH.count("population.put_away")
	return true

## A beaten first form stands up again as the class the original names for it
## (npc_second_form523), where it fell and in the same slot: its own rewards
## were paid, and the slot's respawn or the boss timer starts when the last form
## dies. A form that cannot appear (no original body) ends the life as before.
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const SUMMONED_BOSS = preload("res://scripts/dungeons/summoned_boss523.gd")
const DUNGEON_BOSS = preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const ALBINO_LAB = preload("res://scripts/dungeons/albino_lab523.gd")
const GIRTAS = preload("res://scripts/dungeons/girtas_raid523.gd")
const FORM_DELAY: float = 1.0
func _change_form(slot: Dictionary, monster: CharacterBody2D) -> bool:
	var first: String = str(slot.region.get("source_m_key", ""))
	var form: int = FORMS.next_form(monster.source_m_npc_id) if not first.is_empty() else 0
	if form == 0 or not FORMS.follows(FORMS.npc_of(first), form): return false
	var next_key: String = FORMS.form_key(first, form)
	if not _form_ready(slot.region, next_key): return false
	slot.form = next_key
	slot.form_at = monster.global_position
	slot.remaining = FORM_DELAY
	slot.erase("admission_kept")
	if _director_kept(slot.region):
		boss_director.changed(str(field.data.map_id), slot.region, form, monster)
		_clear_summons(monster.get_instance_id())
	return true

## Regions whose life and return the boss director keeps.
static func _director_kept(region: Dictionary) -> bool:
	return str(region.get("mode","normal")) == "boss" or region.has("hidden_monster")

func _form_ready(region: Dictionary, next_key: String) -> bool:
	if not has_record(next_key):
		var record: Dictionary = _roster_for(next_key, str(field.data.map_id), bool(region.get("source_m_allow_contextual", false)))
		if record.is_empty(): return false
		records[next_key] = record
		if _foldable(record, next_key): _fold_queue.append(next_key)
	return bool(_patch523_resolved_admission(record_of(next_key)).get("ok", false))

## The kinds a region is about to spawn on a map entry.
func _entry_kinds(region: Dictionary) -> Array:
	return region.get("monster_types", [])

## The kinds this slot spawns now: its region's, or the later form its life has
## reached (a boss's is kept with its saved life).
func _slot_kinds(slot: Dictionary) -> Array:
	var region: Dictionary = slot.get("region", {})
	if _director_kept(region) and region.has("source_m_key"):
		# Always the kept life's own form: rooms that share one boss (나그바스)
		# must not carry it into the next life.
		var form: int = boss_director.form_of(str(field.data.map_id), region)
		var next_key: String = FORMS.form_key(str(region.source_m_key), form) if form > 0 and FORMS.follows(FORMS.npc_of(str(region.source_m_key)), form) else ""
		if not next_key.is_empty() and (slot.get("form") == next_key or _form_ready(region, next_key)): slot.form = next_key
		else: slot.erase("form")
	return [slot.form] if slot.has("form") else region.get("monster_types", [])

func _queue_instant(slot: Dictionary, delay: float) -> void:
	slot.remaining = 0.0
	slot.instant_due = true
	slot.instant_at = _hunt_clock + delay
	pending_spawn_ids[int(slot.slot_id)] = true
	_instant_due.append(slot)

## At most one hunting spot monster per frame. The spawn itself is the ordinary
## one (admission, floor search, pooled actor, setup).
func _drain_instant() -> void:
	if _instant_due.is_empty() or not _instant_open(): return
	for index: int in _instant_due.size():
		var slot: Dictionary = _instant_due[index]
		if float(slot.instant_at) > _hunt_clock: continue
		_instant_due.remove_at(index)
		pending_spawn_ids.erase(int(slot.slot_id))
		if not _zone_active(slot.region) or not _spot_in_reach(slot.region):
			slot.erase("instant_due")
			return
		_spawn_slot(slot)
		if is_instance_valid(slot.monster) or slot.has("patch523_spawn_hold"):
			slot.erase("instant_due")
			slot.spawn_failures = 0
		elif slot.region.has("source_open_windows") and float(slot.remaining) >= 1.0:
			# Its weekly window is closed: the sweep looks again when it opens.
			slot.erase("instant_due")
		elif not slot.has("budget_deferred"):
			# No free floor point (or the field's actor limit): look again soon.
			slot.search_failed = false
			if int(slot.get("spawn_failures", 0)) < INSTANT_TRIES:
				slot.spawn_failures = int(slot.get("spawn_failures", 0)) + 1
				_queue_instant(slot, INSTANT_RETRY_SECONDS)
			else:
				slot.erase("instant_due")
				slot.remaining = minf(SPOT_RETRY_MAX, _spawn_retry_delay(slot))
		return

func _instant_open() -> bool:
	return true

## Whether a spawn point of this spot can lie near enough to the player.
func _spot_in_reach(_region: Dictionary) -> bool:
	return true

# The live Elf defence is won only when these slots are clear at the same
# tick. Keep their already drawn authored delays, even before target capture.
func _active_elf_clear() -> bool:
	if field == null or not (world is TwilightWorld): return false
	var land: int = int(field.data.get("source_land_id",-1))
	if land <= 0: return false
	var run: Dictionary = world.content523.elf_run()
	return not run.is_empty() and int(run.get("land",-1)) == land

func _queue_due_hunts() -> void:
	# Hand off to the existing bounded queue: no new spawn, location, visibility,
	# terrain, build-token or distance policy. Congestion may delay placement.
	for i: int in INITIAL_SPAWNS_PER_FRAME:
		if _hunt_head == _hunt_tail: break
		var entry: Dictionary = _hunt_due[_hunt_head]
		if _hunt_clock + 1e-9 < float(entry.at): break
		_hunt_due.erase(_hunt_head)
		_hunt_head += 1
		var slot: Dictionary = entry.slot
		slot.remaining = 0.0
		pending_initial_spawns.append(slot)

func recycle(monster: CharacterBody2D) -> bool:
	if not is_instance_valid(monster) or monster.is_queued_for_deletion(): return false
	if not monster.dead or int(monster.get_meta("population_generation",-1))!=generation: return false
	if available.has(monster): return true
	if available.size()>=MAX_POOL: return false
	monster.hide()
	monster.retire_for_pool()
	monster.reparent(pool_root,false)
	available.append(monster)
	available_since[monster.get_instance_id()]=Time.get_ticks_msec()
	return true

func _trim_pool(target: int, force: bool) -> void:
	var now: int=Time.get_ticks_msec()
	for index: int in range(available.size()-1,-1,-1):
		var monster: TwilightMonster=available[index]
		if is_instance_valid(monster) and not monster.is_queued_for_deletion():continue
		if is_instance_valid(monster):available_since.erase(monster.get_instance_id())
		available.remove_at(index)
	while available.size()>target:
		var candidate: TwilightMonster=available[0]
		if not force and now-int(available_since.get(candidate.get_instance_id(),now))<IDLE_POOL_AGE_MS:break
		available.pop_front()
		available_since.erase(candidate.get_instance_id())
		candidate.queue_free()

func alert_social(source: CharacterBody2D) -> void:
	# Bound pack assistance and reject retired, returning, unsafe or unrelated
	# helpers. A wall blocks local aggro propagation just like movement.
	if field==null or not is_instance_valid(source) or source.dead or source.returning_home:
		return
	if not is_instance_valid(world) or not is_instance_valid(world.player):
		return
	var radius: float = clampf(float(source.ai.get("social_radius",0)),0.0,360.0)
	var group: String = str(source.ai.get("social_group",""))
	if radius <= 0.0 or group.strip_edges().is_empty():
		return
	var safe: bool = field.is_safe(world.player.global_position)
	var hidden: bool = world.has_method("is_player_concealed") and world.is_player_concealed()
	if safe or hidden:
		return
	var candidates: Array[CharacterBody2D] = []
	for slot: Dictionary in _wake_list():
		var other: TwilightMonster = slot.monster as TwilightMonster if is_instance_valid(slot.monster) else null
		if not is_instance_valid(other) or other.dead or other==source or not other.is_physics_processing():
			continue
		var leash: float = float(other.ai.get("leash_distance",1050.))
		if not AI_POLICY.can_assist(group,str(other.ai.get("social_group","")),
			other.global_position.distance_to(source.global_position),
			other.global_position.distance_to(other.home_position),
			world.player.global_position.distance_to(other.home_position),
			leash,radius,safe,hidden,other.returning_home):
			continue
		if not field.line_clear(source.global_position,other.global_position):
			continue
		candidates.append(other)
	# Nearest valid allies receive the call, not arbitrary spawn-slot order.
	candidates.sort_custom(func(a: TwilightMonster,b: TwilightMonster) -> bool:
		return a.global_position.distance_squared_to(source.global_position) < b.global_position.distance_squared_to(source.global_position))
	for index: int in range(mini(AI_POLICY.MAX_SOCIAL_ASSIST,candidates.size())):
		var ally: TwilightMonster = candidates[index]
		ally.aggro_remaining = maxf(ally.aggro_remaining,8.0)
		ally.repath_cooldown = 0.0

func restore_boss_hp(monster: CharacterBody2D, state: Dictionary) -> void:
	# Resolve regional maximum at the final validated restored position.
	if int(state.get("hp",-1)) > 0:
		monster.hp = mini(monster.max_hp,int(state.hp))
		monster.hp_bar.max_value = monster.max_hp; monster.hp_bar.value = monster.hp

## Helpers whose first picture is still being read (setup() refuses with
## "current523_view_deferred"): tried again shortly, like a field slot. A call
## that could not be answered in time, or whose caller is gone, is dropped.
const SUMMON_RETRY_SECONDS: float = 0.2
const SUMMON_WAIT_SECONDS: float = 5.0
var _summon_waits: Array[Dictionary] = []

## arrived is called with each helper that comes after this call has returned.
func summon_for(owner: CharacterBody2D, requested: int = 2, arrived: Callable = Callable()) -> Array[CharacterBody2D]:
	var spawned: Array[CharacterBody2D] = []
	var owned: int = 0
	for value: Dictionary in summons:
		if int(value.owner)==owner.get_instance_id() and is_instance_valid(value.monster): owned += 1
	for value: Dictionary in _summon_waits:
		if int(value.owner)==owner.get_instance_id(): owned += 1
	if owned>=4: return spawned
	var region: Dictionary = {}
	for slot: Dictionary in slots:
		if str(slot.region.get("mode","normal"))=="normal": region = slot.region; break
	if region.is_empty() or field == null: return spawned
	for i: int in range(mini(clampi(requested,1,4),4-owned)):
		var p: Vector2 = owner.global_position+Vector2.from_angle(float(i)*PI)*100.
		if not field.walkable(p) or not field.point_clear(p) or field.is_safe(p): continue
		var record: Dictionary = record_of(str(region.monster_types[i%region.monster_types.size()])).duplicate(true)
		record["drop"] = []
		var monster: TwilightMonster = _place_summon(owner,record,p)
		if monster!=null: spawned.append(monster)
		elif _summon_deferred:
			_summon_waits.append({"owner":owner.get_instance_id(),"life":owner.life_id,"record":record,"point":p,
				"arrived":arrived,"clock":SUMMON_RETRY_SECONDS,"left":SUMMON_WAIT_SECONDS})
	return spawned

## Whether the last _place_summon() failed only because the picture is not read yet.
var _summon_deferred: bool = false

func _place_summon(owner: CharacterBody2D, record: Dictionary, p: Vector2) -> CharacterBody2D:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	monster.position = world.monsters_root.to_local(p)
	world.monsters_root.add_child(monster)
	monster.global_position = p
	_summon_deferred = false
	if not monster.setup(record,world.player,world,world._monster_texture(record)):
		_summon_deferred = str(monster.get_meta("patch523_spawn_hold",""))=="current523_view_deferred"
		return null
	monster.local_power = true
	monster.home_position = owner.home_position
	monster.collision_mask = 4
	monster.aggro_remaining = 20.
	monster.set_meta("summoned",true)
	monster.died.connect(world._on_monster_died)
	monster.player_hit.connect(world._on_player_hit)
	monster.selected.connect(world._select_monster)
	summons.append({"owner":owner.get_instance_id(),"monster":monster})
	return monster

## One setup a frame at most.
func _drain_summon_waits(delta: float) -> void:
	var tried: bool = false
	for entry: Dictionary in _summon_waits.duplicate():
		entry.clock -= delta
		entry.left -= delta
		var owner: TwilightMonster = instance_from_id(int(entry.owner)) as TwilightMonster
		if entry.left<=0. or not is_instance_valid(owner) or owner.dead or owner.is_queued_for_deletion() or owner.life_id!=int(entry.life):
			_summon_waits.erase(entry)
			continue
		if tried or entry.clock>0.: continue
		tried = true
		entry.clock = SUMMON_RETRY_SECONDS
		var monster: TwilightMonster = _place_summon(owner,entry.record,entry.point)
		if monster==null and _summon_deferred: continue
		_summon_waits.erase(entry)
		if monster!=null and (entry.arrived as Callable).is_valid(): entry.arrived.call(monster)

func retire_summoned(monster: CharacterBody2D) -> void:
	for entry: Dictionary in summons.duplicate():
		if entry.monster == monster: summons.erase(entry)
	if is_instance_valid(monster): monster.queue_free()

func _clear_summons(owner: int = -1) -> void:
	for i: int in range(_summon_waits.size()-1,-1,-1):
		if owner==-1 or int(_summon_waits[i].owner)==owner: _summon_waits.remove_at(i)
	for i: int in range(summons.size()-1,-1,-1):
		if owner!=-1 and int(summons[i].owner)!=owner: continue
		var monster: Variant = summons[i].monster
		if is_instance_valid(monster): monster.queue_free()
		summons.remove_at(i)

func capture_bosses() -> void:
	if field==null: return
	for slot: Dictionary in _boss_slots():
		if is_instance_valid(slot.monster): boss_director.capture(str(field.data.map_id),slot.region,slot.monster as TwilightMonster)
	for slot: Dictionary in _hidden_slots():
		if is_instance_valid(slot.monster) and _keeps_life(slot.region): boss_director.capture(str(field.data.map_id),slot.region,slot.monster as TwilightMonster)

func export_state() -> Dictionary:
	capture_bosses()
	return boss_director.export_state()

func import_state(value: Variant) -> void:
	boss_director.import_state(value)

var _slot_delta: float = 0.0

func _process(delta: float) -> void:
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_process_step(delta)
	FRAME_HITCH.add_self("field_population", hitch_started, hitch_nested)

func _process_step(delta: float) -> void:
	if field==null: return
	if _preadmit_in_play or not _boss_prewarm_queue.is_empty(): _entry_work_step()
	elif idle_prewarm_pending(): _idle_prewarm_step()
	elif pending_initial_spawns.is_empty(): _fold_step()
	boss_director.tick(delta)
	if not _summon_waits.is_empty(): _drain_summon_waits(delta)
	_fill_remaining = maxf(0.0, _fill_remaining - delta)
	_spawn_tokens = minf(STEADY_SPAWN_BURST, _spawn_tokens + delta * STEADY_SPAWNS_PER_SECOND)
	var drain_started: int = FRAME_HITCH.now()
	_hunt_clock += delta
	# Never in the frame of a sweep: the sweep's ordinary spawns would find the
	# frame closed after paying their respawn tokens.
	if not _instant_due.is_empty() and wake_clock > delta: _drain_instant()
	if _hunt_head != _hunt_tail: _queue_due_hunts()
	_drain_initial_spawns()
	FRAME_HITCH.detail("population.drain", drain_started)
	wake_clock -= delta
	_slot_delta += delta
	var refresh: bool = wake_clock<=0.
	# Other respawn timers and activity run at the 0.4 s wake; walking
	# all slots (810 on aden_world) every frame cost ~4 ms per frame on the
	# phone (2026-11-15: field_population 124 ms per second). Timers receive
	# the time since the previous wake, so cooldowns are unchanged.
	if not refresh: return
	if summoned_until > 0.0 and Time.get_unix_time_from_system() >= summoned_until: SUMMONED_BOSS.expire(self)
	wake_clock = .4
	delta = _slot_delta
	_slot_delta = 0.0
	var wake_started: int = FRAME_HITCH.now()
	_wake_slots(delta, refresh)
	FRAME_HITCH.detail("population.wake", wake_started)

func _wake_slots(delta: float, refresh: bool) -> void:
	var trim_started: int = Time.get_ticks_usec()
	_trim_pool(IDLE_POOL_TARGET,false)
	FRAME_HITCH.detail("population.wake_trim", trim_started)
	var search_spent: int = 0
	var activity_spent: int = 0
	var woken: Array[CharacterBody2D] = []
	_unpark_near()
	var to_park: Array = []
	for slot: Dictionary in _wake_list():
		if pending_spawn_ids.has(int(slot.slot_id)):continue
		var monster: TwilightMonster = slot.monster as TwilightMonster if is_instance_valid(slot.monster) else null
		if not is_instance_valid(monster):
			slot.remaining = maxf(0.,float(slot.remaining)-delta)
			if float(slot.remaining)<=0. and (refresh or str(slot.region.get("mode",""))=="boss") and not _zone_active(slot.region):
				# Expired and out of its zone: nothing changes until the player
				# comes near, so it waits off the sweep (see _park).
				if str(slot.region.get("mode",""))!="boss":to_park.append(slot)
				continue
			if float(slot.remaining)<=0. and (refresh or str(slot.region.get("mode",""))=="boss"):
				if slot.region.has("hotspot"):
					# A spot the player comes to fills on its own pace. In the
					# shared one (tokens, slot order) it was still short after a
					# minute beside a busy field.
					if not slot.has("retry_queued") and _spot_in_reach(slot.region): _queue_instant(slot, SPOT_FILL_SECONDS * _instant_due.size())
					continue
				if slot.region.has("source_game_id") or slot.region.has("local_habitat"):
					pending_initial_spawns.append(slot)
					pending_spawn_ids[int(slot.slot_id)]=true
					continue
				var boss_slot: bool = str(slot.region.get("mode","normal"))=="boss"
				if not boss_slot and search_spent>=SPAWN_SEARCH_BUDGET_USEC:continue
				if not boss_slot and not _take_spawn_token():continue
				var search_started: int = Time.get_ticks_usec()
				_spawn_slot(slot)
				FRAME_HITCH.detail("population.wake_spawn", search_started)
				if not boss_slot:search_spent += Time.get_ticks_usec()-search_started
				if slot.has("patch523_spawn_hold"): continue
				# Its place is in view: it asks again after the same short wait.
				# Counted as a failed search, it stayed away up to a minute more.
				if slot.erase("in_view_wait"): continue
				# Full/blocked regions can fail all 64–160 candidate probes. Do not
				# repeat that costly search at every 0.4s wake until a later retry.
				# Successful spawns and boss cooldown semantics remain unchanged.
				if not is_instance_valid(slot.monster) and str(slot.region.get("mode","normal"))!="boss":
					slot.remaining = _spawn_retry_delay(slot)
				elif not is_instance_valid(slot.monster) and bool(slot.get("search_failed",false)):
					# A boss the director allows but whose floor search found no
					# point retried this full search every frame (~12 ms per frame on
					# aden_world). Back off like normal slots; director cooldowns
					# and refusals stay as they were.
					slot.remaining = _spawn_retry_delay(slot)
				elif is_instance_valid(slot.monster):slot.spawn_failures = 0
				slot.search_failed = false
		elif refresh and bool((slot.get("region",{}) as Dictionary).get("source_naturally_disappear",false)) and not monster.dead and SOURCE_SPAWNS.seconds_until_open(slot.region.source_open_windows, int(Time.get_unix_time_from_system())) != 0:
			# NaturallyDisappear: the pack's actors leave when its window closes
			# (no death: no reward, no boss timer); the slot waits for the next.
			slot.monster = null
			slot.erase("form")
			if _keeps_life(slot.region): boss_director.state_for(str(field.data.map_id), slot.region).erase("form")
			slot.remaining = 1.0
			_clear_summons(monster.get_instance_id())
			monster.set_physics_process(false)
			monster.hide()
			monster.queue_free()
		elif refresh:
			var activity_started: int = Time.get_ticks_usec()
			_update_activity(monster)
			activity_spent += Time.get_ticks_usec()-activity_started
			if refresh and monster.is_physics_processing(): woken.append(monster)
	_park(to_park)
	# One summed row for the per-actor activity pass (not one row per actor).
	if activity_spent > 0: FRAME_HITCH.detail("population.wake_activity", Time.get_ticks_usec()-activity_spent)
	var cap_started: int = Time.get_ticks_usec()
	if refresh: _cap_awake(woken)
	FRAME_HITCH.detail("population.wake_cap", cap_started)

## At most MAX_AWAKE actors run AI and physics at once. Actors on or near the
## screen and busy ones (dead, engaged, returning, status-affected, bosses)
## always stay awake; the remaining places go to the nearest off-screen
## actors and the rest sleep until a later 0.4 s sweep picks them again. A
## sleeping actor does no per-frame work (no physics callback at all).
const MAX_AWAKE: int = 12
const AWAKE_VIEW_MARGIN: float = 240.0

static func awake_busy(monster: CharacterBody2D) -> bool:
	return monster.dead or monster.is_boss or monster.motion.active or monster.aggro_remaining>0 or monster.returning_home or monster.poison_remaining>0 or monster.bleed_remaining>0 or monster.slow_remaining>0 or monster.is_stunned() or monster.is_held() or monster.is_feared() or monster.is_silenced()

## The world rect the camera shows, grown by AWAKE_VIEW_MARGIN; empty without a camera.
func awake_view() -> Rect2:
	var actor: Variant = world.get("player") if world != null else null
	var camera: Camera2D = (actor as Object).get("camera") as Camera2D if actor is Object and is_instance_valid(actor) else null
	if camera == null or not camera.is_inside_tree(): return Rect2()
	var extent: Vector2 = get_viewport().get_visible_rect().size/camera.zoom
	return Rect2(camera.get_screen_center_position()-extent*.5,extent).grow(AWAKE_VIEW_MARGIN)

func _cap_awake(woken: Array[CharacterBody2D]) -> void:
	FRAME_HITCH.count("population.awake_candidates", woken.size())
	if woken.size() <= MAX_AWAKE: return
	var view: Rect2 = awake_view()
	var kept: int = 0
	var optional: Array = []
	var center: Vector2 = world.player.global_position
	for monster: TwilightMonster in woken:
		if awake_busy(monster) or (view.has_area() and view.has_point(monster.global_position)): kept += 1
		else: optional.append([monster.global_position.distance_squared_to(center), monster.get_instance_id(), monster])
	optional.sort()
	var slept: int = 0
	for index: int in optional.size():
		if kept + index < MAX_AWAKE: continue
		var monster: TwilightMonster = optional[index][2]
		monster.note_asleep()
		monster.set_physics_process(false)
		monster.velocity = Vector2.ZERO
		slept += 1
	FRAME_HITCH.count("population.awake_capped", slept)

func _spawn_retry_delay(slot: Dictionary) -> float:
	var failures: int = int(slot.get("spawn_failures",0))+1
	slot.spawn_failures = failures
	return minf(SPAWN_RETRY_MAX,SPAWN_RETRY_MIN*pow(2.0,failures-1))*retry_jitter.randf_range(.8,1.2)

func _drain_initial_spawns() -> void:
	var spawn_start: int=Time.get_ticks_usec()
	var initial_count: int=0
	while not pending_initial_spawns.is_empty() and initial_count<INITIAL_SPAWNS_PER_FRAME:
		if initial_count>0 and Time.get_ticks_usec()-spawn_start>=INITIAL_SPAWN_BUDGET_USEC:break
		if str(pending_initial_spawns[0].region.get("mode","normal"))!="boss" and not _take_spawn_token():break
		var pending: Dictionary=pending_initial_spawns.pop_front()
		pending_spawn_ids.erase(int(pending.slot_id))
		if _zone_active(pending.region):
			_spawn_slot(pending)
			if pending.erase("in_view_wait"):pass
			elif not is_instance_valid(pending.monster) and not pending.has("patch523_spawn_hold"):pending.remaining=maxf(_spawn_retry_delay(pending),float(pending.remaining))
			else:pending.spawn_failures=0
		initial_count+=1

func _update_activity(monster: CharacterBody2D) -> void:
	var distance: float=monster.global_position.distance_to(world.player.global_position)
	var awake: bool=distance<float(field.data.streaming.monster_sleep_distance)
	if awake:monster.restore_visual()
	else:monster.note_asleep()
	monster.set_physics_process(awake)
	if not awake:monster.velocity=Vector2.ZERO


## --- Parked slots ---------------------------------------------------------------
## A slot that is empty, expired (remaining 0), not a boss and outside its zone
## has nothing to do at a wake until the player comes near: its timer is
## already 0 and _zone_active is false. A 523 field has ~6,300 such slots and
## re-checking every one each 0.4 s wake cost ~60 ms on the phone. Such slots
## wait under the keys of _park_keys(region) and return to the sweep whenever
## the player's _near_park_key() is one of them. Maps whose _park_keys is
## empty (the default) never park, so their sweep is unchanged.
var _parked: Dictionary = {} # slot_id -> true
## Key -> ids of the slots under it. A slot is listed once under each of its
## keys (about eight per slot of a 523 field) and stays listed when it returns
## to the sweep: _parked alone says which of them are waiting.
var _park_buckets: Dictionary = {}
var _park_listed := PackedByteArray() # by slot_id, 1: already in the buckets
var _visit: Array = []
var _visit_ready: bool = false

func _park_keys(_region: Dictionary) -> Array:
	return []

func _near_park_key() -> Variant:
	return null

func _reset_parking() -> void:
	_parked.clear()
	_park_buckets.clear()
	_park_listed.clear()
	_visit = []
	_visit_ready = false

## The slots a wake visits: every slot except the parked ones, in slot order.
## Live and boss slots are never parked.
var _visit_of: Array = []
var _visit_size: int = -1

func _wake_list() -> Array:
	# Slots replaced or grown outside configure (fixtures, tools) start over.
	if not is_same(_visit_of, slots) or _visit_size != slots.size():
		_reset_parking()
		_visit_of = slots
		_visit_size = slots.size()
	if not _visit_ready:
		_visit = []
		for slot: Dictionary in slots:
			if not _parked.has(int(slot.slot_id)):_visit.append(slot)
		_visit_ready = true
	return _visit

func parked_count() -> int:
	return _parked.size()

func _park(candidates: Array) -> void:
	var parked_now: Dictionary = {}
	if _park_listed.size() < slots.size():
		var more := PackedByteArray()
		more.resize(slots.size() - _park_listed.size())
		more.fill(0)
		_park_listed.append_array(more)
	for slot: Dictionary in candidates:
		var id: int = int(slot.slot_id)
		if _parked.has(id) or is_instance_valid(slot.monster) or float(slot.remaining) > 0.0 or str(slot.region.get("mode",""))=="boss":continue
		# Listed by its place in `slots`; anything else stays on the sweep.
		if id < 0 or id >= slots.size() or not is_same(slots[id], slot):continue
		if _park_listed[id] == 0:
			var keys: Array = _park_keys(slot.region)
			if keys.is_empty():continue
			for key: Variant in keys:
				var ids: PackedInt32Array = _park_buckets.get(key, PackedInt32Array())
				ids.append(id)
				_park_buckets[key] = ids
			_park_listed[id] = 1
		_parked[id] = true
		parked_now[id] = true
	if parked_now.is_empty() or not _visit_ready:return
	var kept: Array = []
	for slot: Dictionary in _visit:
		if not parked_now.has(int(slot.slot_id)):kept.append(slot)
	_visit = kept

func _unpark_near() -> void:
	if _park_buckets.is_empty():return
	var key: Variant = _near_park_key()
	if key == null or not _park_buckets.has(key):return
	var returning: Array = []
	for id: int in _park_buckets[key]:
		if _parked.erase(id) and id < slots.size():returning.append(slots[id])
	if returning.is_empty() or not _visit_ready:return
	_visit.append_array(returning)
	_visit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.slot_id) < int(b.slot_id))
