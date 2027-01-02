extends RefCounted
## Own source-field/session lifecycle; host progress and transactions stay owned by Main.
const EVENT_PICTURES=preload("res://scripts/animation/event_pictures523.gd")
const OPTIONS = preload("res://scripts/maps/current523_aden_play_options.gd")
const RENDERER = preload("res://scripts/maps/current523_aden_play_renderer.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const STATIC_SPR=preload("res://scripts/maps/current523_static_spr.gd")
const TRAVEL_PAYMENT=preload("res://scripts/maps/current523_map_travel_payment.gd")
const SOURCE_SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const SOURCE_POPULATION=preload("res://scripts/maps/current523_source_population.gd")
const TOWN_NPCS=preload("res://scripts/npc/source523_town_npcs.gd")
const TOWN_NPC_BODIES=preload("res://scripts/npc/source523_town_npc_bodies.gd")
const HOST=preload("res://scripts/maps/current523_host.gd")
## Land travel steps are frame hitch details ("land.<step>"): the phone's
## Land teleport frames were almost all "other" (523.1250: 9.5 s, 6.6 s).
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
var active: bool = false
## Source-field actors live in their own root/population. The host Aden root
## and population stay paused for return and keep their saved boss state.
var _source_population: FieldPopulation
var _source_monsters: Node2D
var _town_npc_bodies: Node2D
var _host_population: FieldPopulation
var _host_monsters: Node2D
var spawn_summary: Dictionary = {}
## One return landing per controller. No references to fields or actors.
var _aden_regions: Dictionary = {}
var _aden_town: Dictionary = {}
var problem: String = ""
var settings: Dictionary = {}
var _world_ref: WeakRef
var _prior: FieldRenderer
var _prior_visible: bool = false
var _prior_mode: int = Node.PROCESS_MODE_INHERIT
## P3-A step 1: while a source field is active the hidden prior field renderer
## (its chunks, textures and tile leases) is released and rebuilt on return.
## Only that renderer: host monsters, population and logic state stay as-is.
const RELEASE_PRIOR_RENDERER := true
var release_prior_renderer: bool = RELEASE_PRIOR_RENDERER
## What the released renderer looked like, for an equivalent rebuild.
var _prior_released: Dictionary = {}
## Last release/rebuild outcome (diagnostics and tests).
var prior_renderer_report: Dictionary = {}
var _renderer: FieldRenderer
var _notice: CanvasLayer
var source_owned: bool = false
var saving_prior_snapshot: bool = false
var _source_field: OriginalPlayableField
var _source_physics: StaticBody2D
var _prior_world: Dictionary = {}
var _paused_nodes: Array[Dictionary] = []
var _portals: RefCounted
# PR230 owns definition verification and tables. This optional bridge consumes
# copied contexts from that module; it is not a second definition catalog.
const DEFINITION_PACK_SHA256="2de8cebbcf486e5c2afa3e471ddc0cceeebe20ab8389916291eb24a5739ffa90"
const SOURCE_TRAVEL=preload("res://scripts/maps/current523_source_travel.gd")
const ACTOR_CONTEXT=preload("res://scripts/maps/current523_map_runtime_context.gd")
const MAP_TIME=preload("res://scripts/maps/current523_map_time_pool.gd")
var _map_time: RefCounted
var _map_time_timer: Timer
var _active_entry_context: Dictionary={}
var _session_condition_identity: Dictionary={}
var _last_map_time: Dictionary={}
var _last_source_transition: Dictionary={}
# Start/return village: original M Locations473 "[리스타트 좌표] 기란 마을"
# (사용자 결정 2026-11-17, was Aden Locations166). Universal return selection is
# the user's own policy: no original table maps a Territory to its village.
const START_VILLAGE=preload("res://scripts/maps/current523_start_village.gd")
const ADEN_RETURN_LOCATION=START_VILLAGE.LOCATION
const ADEN_RETURN_POLICY=START_VILLAGE.POLICY
var _source_portal_provider: RefCounted
var _source_travel_busy: bool=false
## Last start-position repair of _open_source (empty when none was needed).
var entry_recovery: Dictionary = {}
## Last runtime actor position repair reported by the renderer.
var last_position_recovery: Dictionary = {}
var _last_recovery_notice_msec: int = -100000
var _portal_definition_generation: int=0
const GENERIC_CATALOG=preload("res://scripts/maps/current523_source_pack.gd")
const GENERIC_TILES=preload("res://scripts/maps/current523_tile_pack.gd")
const LANDING_AVAILABILITY = preload("res://scripts/maps/current523_landing_availability.gd")
const PREBAKE_HANDOFF=preload("res://scripts/boot/source523_prebake_handoff.gd")
var _cached_catalog: RefCounted
var _cached_tiles: RefCounted
var _catalog_loads: int=0
var _tile_metadata_loads: int=0
var _catalog_handoffs: int=0
var _tile_metadata_handoffs: int=0

func _catalog_for(options: Dictionary) -> RefCounted:
	if _cached_catalog!=null and _cached_catalog.matches_manifest(options.raw_root,options.source_manifest_sha256): return _cached_catalog
	var candidate: RefCounted=PREBAKE_HANDOFF.take("maps",options.raw_root,options.source_manifest_sha256)
	if candidate!=null:
		_cached_catalog=candidate; _catalog_handoffs+=1
		return candidate
	candidate=GENERIC_CATALOG.new()
	if not candidate.load_catalog(options.raw_root,options.source_manifest_sha256): problem=candidate.problem; return null
	_cached_catalog=candidate; _catalog_loads+=1
	return candidate

func _tiles_for(options: Dictionary) -> RefCounted:
	if _cached_tiles!=null and _cached_tiles.matches_manifest(options.tile_root,options.tile_manifest_sha256): return _cached_tiles
	var candidate: RefCounted=PREBAKE_HANDOFF.take("tiles",options.tile_root,options.tile_manifest_sha256)
	if candidate!=null:
		_cached_tiles=candidate; _tile_metadata_handoffs+=1
		return candidate
	candidate=GENERIC_TILES.new()
	if not candidate.load_pack(options.tile_root,options.tile_manifest_sha256): problem=candidate.problem; return null
	_cached_tiles=candidate; _tile_metadata_loads+=1
	return candidate

func input_cache_metrics() -> Dictionary:
	return {"source_catalog_loads":_catalog_loads,"tile_catalog_loads":_tile_metadata_loads,"tile_cache_size":_cached_tiles.cache_size() if _cached_tiles!=null else 0,"source_catalog_handoffs":_catalog_handoffs,"tile_catalog_handoffs":_tile_metadata_handoffs}

func configure(world: Node) -> void:
	_world_ref = weakref(world)
	_map_time=MAP_TIME.new()
	_map_time.configure(world)

## TWILIGHT 근사 (시간 충전석): charge one original LandTimeLimitGroup row only while the
## own map time is in effect (map_open_policy not always-open and map_time_policy
## OWN_MAP_TIME). Otherwise nothing is charged and in_effect is false.
func map_time_in_effect() -> bool:
	return _map_time!=null and _active_entry_context.get("competition_lobby_land",-1)<0 and settings.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1)!=OPTIONS.OWN_ALWAYS_OPEN_V1 and str(settings.get("map_time_policy",OPTIONS.OWN_MAP_TIME))==OPTIONS.OWN_MAP_TIME

func recharge_map_time(group_row: Dictionary, seconds: int) -> Dictionary:
	var world: Node=_world()
	if world==null or _map_time==null:return {"ok":false,"reason":"map_time_world_unavailable","in_effect":false}
	if not map_time_in_effect():return {"ok":false,"reason":"own_map_time_not_in_effect","in_effect":false}
	var result: Dictionary=_map_time.recharge(group_row,ACTOR_CONTEXT.capture(world).get("server_profile",{}),seconds*1000)
	result["in_effect"]=true
	return result

func _world() -> Node:
	return _world_ref.get_ref() as Node if _world_ref != null else null

func _actor_state(world: Node, options: Dictionary={}) -> Dictionary:
	var result: Dictionary=ACTOR_CONTEXT.capture(world)
	result["map_open_policy"]=options.get("map_open_policy",settings.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1))
	return result

func _condition_identity(state: Dictionary) -> Dictionary:
	var result: Dictionary=ACTOR_CONTEXT.identity(state)
	result["map_open_policy"]=state.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1)
	return result

static func _always_open(state: Dictionary) -> bool:
	return state.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1)==OPTIONS.OWN_ALWAYS_OPEN_V1

func _always_open_quote() -> Dictionary:
	return {"ok":true,"policy":OPTIONS.OWN_ALWAYS_OPEN_V1,"remaining_ms":-1,"group_remaining_ms":{},"remaining_by_group":{},"unlimited":true,"time_conditions_waived":true,"lease_settlement_required":_map_time!=null and _map_time.active()}

func _time_groups(context: Dictionary, only_land: int=-1) -> Dictionary:
	if context.get("map_open_policy")==OPTIONS.OWN_ALWAYS_OPEN_V1:return {"ok":true,"groups":[]}
	var conditions: Variant=context.get("land_time_conditions")
	if not conditions is Array:return {"ok":false,"reason":"map_time_definition_context_missing"}
	var by_id: Dictionary={}
	for condition: Variant in conditions:
		if not condition is Dictionary or not condition.get("row") is Dictionary or not condition.get("calendar") is Dictionary:
			return {"ok":false,"reason":"map_time_definition_context_invalid"}
		if only_land>=0 and condition.get("land_id")!=only_land:continue
		var row: Dictionary=condition.row
		var group: Variant=condition.calendar.get("group")
		if not group is Dictionary or not SOURCE_TRAVEL._uint(group.get("ID"),2147483647) or group.ID<1 or row.get("LandTimeLimitGroupID")!=group.ID or row.get("LandID")!=condition.get("land_id"):
			return {"ok":false,"reason":"map_time_group_reference_invalid"}
		var key: String=str(int(group.ID))
		if by_id.has(key) and by_id[key]!=group:return {"ok":false,"reason":"map_time_group_definition_conflict"}
		by_id[key]=group.duplicate(true)
	return {"ok":true,"groups":by_id.values()}

func _with_map_time_quote(context: Dictionary, actor_state: Dictionary, policy: String="") -> Dictionary:
	var result: Dictionary=context.duplicate(true)
	result["map_open_policy"]=actor_state.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1)
	var groups: Dictionary=_time_groups(result)
	var quote: Dictionary={"ok":false,"reason":groups.get("reason","map_time_owner_unavailable")}
	var chosen_policy: String=policy if not policy.is_empty() else str(settings.get("map_time_policy",OPTIONS.OWN_MAP_TIME))
	if _always_open(actor_state):quote=_always_open_quote()
	elif groups.get("ok",false) and _map_time!=null:
		if not groups.groups.is_empty() and chosen_policy!=OPTIONS.OWN_MAP_TIME:quote={"ok":false,"reason":"own_map_time_policy_disabled","policy":chosen_policy}
		else:quote=_map_time.quote(groups.groups,actor_state.get("server_profile",{}))
	result["own_map_time"]=quote.duplicate(true)
	var holds: Array=[]
	if context.get("map_open_policy")!=result.map_open_policy:
		holds.append({"reason":"map_open_policy_context_mismatch"})
	for hold: Variant in result.get("source_travel_holds",[]):
		# Clear only the elapsed-time ownership hold. Dates, weekly conditions,
		# attributes, fees and native trigger semantics are separate contracts.
		if hold is Dictionary and hold.get("reason")=="native_land_time_pool_owner_required" and quote.get("ok",false):continue
		holds.append(hold)
	if not quote.get("ok",false):holds.append({"reason":"own_map_time_unavailable","detail":quote.duplicate(true)})
	result.source_travel_holds=holds
	result.source_travel_hold="native_definition_conditions_require_policy" if not holds.is_empty() else ""
	return result

func _entry_context(land_id: int, asset: String, source_cell: Vector2i, actor_state: Dictionary, time_policy: String="", arrival_waive: Array=[]) -> Dictionary:
	if _source_portal_provider==null or not _source_portal_provider.has_method("land_entry_context_for_actor_state"):
		return {"source_travel_hold":"map_entry_definition_provider_required"}
	var waive: Array=arrival_waive
	if waive.is_empty() and land_id==_content_entry_land: waive=_content_entry_waive
	# The in-Land re-check (level up, policy change) keeps the declarations the
	# arrival into this same Land already passed; MinLevel is never waived.
	if waive.is_empty() and land_id==int(_active_entry_context.get("Land",{}).get("ID",-1)):
		waive=_active_entry_context.get("arrival_waive",[])
	var competition: Script=load("res://scripts/dungeons/competition_dungeon523.gd")
	var lobby: Dictionary={}
	if competition.POLICY in waive or land_id==_resume_land or _active_entry_context.get("competition_lobby_land",-1)==land_id:
		lobby=competition.lobby(land_id,asset)
	var evaluated_state: Dictionary=actor_state.duplicate() if not lobby.is_empty() else actor_state
	if not lobby.is_empty():evaluated_state["map_open_policy"]=OPTIONS.OWN_ALWAYS_OPEN_V1
	var raw: Variant=_source_portal_provider.call("land_entry_context_for_actor_state",land_id,asset,evaluated_state,source_cell)
	if not raw is Dictionary or raw.get("definition_manifest_sha256")!=DEFINITION_PACK_SHA256 or not raw.get("Land") is Dictionary or raw.Land.get("ID")!=land_id or raw.Land.get("AssetPath")!=asset or raw.get("source_cell")!=[source_cell.x,source_cell.y]:
		return {"source_travel_hold":"map_entry_definition_identity_invalid"}
	var result: Dictionary=_with_map_time_quote(raw,evaluated_state,time_policy)
	result["runtime_condition_identity"]=_condition_identity(actor_state)
	if not lobby.is_empty():
		var held: Array=[]
		var skipped: Array=[]
		for condition: Variant in result.get("source_travel_holds",[]):
			if condition is Dictionary and competition.nonlevel_lobby_hold(condition,land_id,lobby):skipped.append(condition)
			else:held.append(condition)
		result["source_travel_holds"]=held
		result["source_travel_hold"]="native_definition_conditions_require_policy" if not held.is_empty() else ""
		result["competition_lobby_land"]=land_id
		result["content_entry_waived"]=skipped
		return result
	if waive.is_empty() and not result.get("source_travel_holds",[]).is_empty() and preload("res://scripts/orim523/orim523.gd").stage_land_ids().has(land_id):
		waive=CONTENT_ENTRY_WAIVE # A saved position inside an Orim stage Land.
	if waive.is_empty() and not result.get("source_travel_holds",[]).is_empty() and preload("res://scripts/content523/content523.gd").content_land_ids().has(land_id):
		waive=preload("res://scripts/content523/content523.gd").REOPEN_WAIVE # A saved position inside an Escaros/elf forest/territory quest Land.
	if waive.is_empty() and land_id==_resume_land and not result.get("source_travel_holds",[]).is_empty():
		waive=RESUME_WAIVE # The character's own saved spot: resuming there is not a teleport arrival.
	if land_id==START_VILLAGE.LAND_ID and START_VILLAGE.in_village(source_cell) and not result.get("source_travel_holds",[]).is_empty():
		# Start/return village (Giran): its ObjectLazyLoad hint does not gate entry.
		waive=waive.duplicate()
		for name: String in START_VILLAGE.ENTRY_WAIVE:
			if not waive.has(name): waive.append(name)
	if not waive.is_empty():
		result["arrival_waive"]=waive.duplicate()
		# A content teleport (enter_source_land) names the in-Land rules that
		# do not gate its own entry; every other hold is kept. A named table
		# (CompetitionDungeonLand) waives that table's Land condition row.
		var kept: Array=[];var waived: Array=[]
		for hold: Variant in result.get("source_travel_holds",[]):
			if hold is Dictionary and hold.get("reason")=="native_attribute_requires_policy" and str(hold.get("type",{}).get("Name","")) in waive:waived.append(hold)
			elif hold is Dictionary and hold.get("reason")=="native_land_condition_requires_policy" and str(hold.get("table","")) in waive:waived.append(hold)
			else:kept.append(hold)
		result.source_travel_holds=kept;result["content_entry_waived"]=waived
		result.source_travel_hold="native_definition_conditions_require_policy" if not kept.is_empty() else ""
	return result

func _prepare_map_session(context: Dictionary, actor_state: Dictionary) -> bool:
	if not str(context.get("source_travel_hold","map_entry_definition_missing")).is_empty():
		problem="원문 지역 조건 보류: "+str(context.get("source_travel_hold"));return false
	if _always_open(actor_state) or context.get("competition_lobby_land",-1)>=0:
		if _map_time==null:problem="이전 맵 시간 세션의 종료 소비자가 없습니다.";return false
		# The transition settles the old lease after its checkpoint succeeds.
		_last_map_time=_always_open_quote();return true
	var groups: Dictionary=_time_groups(context)
	if not groups.get("ok",false) or _map_time==null:
		problem="맵 시간그룹 소비자가 없습니다.";return false
	_last_map_time=_map_time.prepare(groups.groups,actor_state.get("server_profile",{}))
	if not _last_map_time.get("ok",false):
		problem="맵 시간 등록 보류: "+str(_last_map_time.get("reason","unknown"));return false
	return true

func _switch_map_session(land_id: int, context: Dictionary, actor_state: Dictionary, previous_options: Dictionary) -> bool:
	var groups: Dictionary=_time_groups(context)
	if not groups.get("ok",false) or _map_time==null:
		problem="맵 시간 전환 입력을 사용할 수 없습니다."
		if OPTIONS.write(previous_options)!=OK:problem+=" · 이전 위치 설정 복원 실패"
		return false
	_last_map_time=_map_time.switch_session(land_id,groups.get("groups",[]),actor_state.get("server_profile",{}))
	if not _last_map_time.get("ok",false):
		problem="맵 시간 세션 전환 보류: "+str(_last_map_time.get("reason","unknown"))
		if OPTIONS.write(previous_options)!=OK:problem+=" · 이전 위치 설정 복원도 실패했습니다. 현재 필드는 보존합니다."
		return false
	_active_entry_context=context.duplicate(true)
	_session_condition_identity=_condition_identity(actor_state)
	return true

func _start_map_time_monitor(world: Node) -> void:
	if not is_instance_valid(_map_time_timer):
		_map_time_timer=Timer.new()
		_map_time_timer.name="Current523MapTimeMonitor"
		_map_time_timer.process_mode=Node.PROCESS_MODE_ALWAYS
		# Own monitoring cadence, not a native M tick or reset interval.
		_map_time_timer.wait_time=1.0
		_map_time_timer.timeout.connect(_map_time_tick)
		world.add_child(_map_time_timer)
	_map_time_timer.start()

func _map_time_tick() -> void:
	if not active or not source_owned or settings.get("navigation_profile")!=OPTIONS.GENERIC:return
	var world: Node=_world()
	if not is_instance_valid(world) or _source_travel_busy or saving_prior_snapshot:return
	if world.has_method("_notice_no_space") and OPTIONS.take_unsaved_notice():world.call("_notice_no_space",ERR_FILE_CANT_WRITE)
	var state: Dictionary=_actor_state(world)
	var identity: Dictionary=_condition_identity(state)
	var reason: String=""
	if identity.get("server_profile")!=_session_condition_identity.get("server_profile"):
		reason="서버 문맥이 바뀌어 원문 맵 세션을 종료합니다."
	elif identity!=_session_condition_identity:
		var cell: Vector2i=_source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
		var context: Dictionary=_entry_context(int(settings.native_land_id),str(_source_field.get("source_asset")),cell,state,"",_stay_waive())
		if not str(context.get("source_travel_hold","missing")).is_empty():reason="현재 지역의 원문 조건이 변경되거나 미확인 상태입니다."
		else:_active_entry_context=context;_session_condition_identity=identity
	var local_lobby: bool=_active_entry_context.get("competition_lobby_land",-1)>=0
	if not _always_open(state) and not local_lobby:
		for condition: Dictionary in _active_entry_context.get("land_time_conditions",[]):
			var calendar: Dictionary=condition.get("calendar",{})
			if calendar.get("status")=="open":
				var window: Dictionary=calendar.get("window",{})
				if not str(state.get("calendar_hold","missing")).is_empty() or state.now_unix<window.get("start_unix",0) or state.now_unix>=window.get("end_unix",0):reason="원문 지역의 기간이 종료되거나 달력 문맥을 사용할 수 없습니다."
	if _map_time!=null and _map_time.active():
		if _always_open(state) or local_lobby:
			_last_map_time=_map_time.end_session()
			if not _last_map_time.get("ok",false):reason="이전 맵 시간 세션의 종료 정산을 저장할 수 없습니다."
		elif not _map_time.pulse():reason="맵 잔여시간이 만료되었거나 시간 저장을 계속할 수 없습니다."
	if not reason.is_empty():world.call("close_current523_aden_play",false,reason)

## Re-checking the Land the player is already in (actor state changed, e.g.
## a level-up) is not an arrival: the attributes waived when the session
## entered stay waived, and NoTeleportCome (no teleporting into a territory)
## cannot hold a player who walked in, as for a saved spot (RESUME_WAIVE).
## Without it a level change inside such a territory closed the session
## (Aden NoTeleportCome territory 118243; original-pack run 2026-12-10).
func _stay_waive() -> Array:
	var names: Array = RESUME_WAIVE.duplicate()
	for hold: Variant in _active_entry_context.get("content_entry_waived", []):
		if not hold is Dictionary: continue
		var name: String = str(hold.get("type", {}).get("Name", "")) if hold.get("reason") == "native_attribute_requires_policy" else str(hold.get("table", ""))
		if not name.is_empty() and not names.has(name): names.append(name)
	return names

func open(value: Dictionary) -> bool:
	problem = ""
	if active: problem = "아덴 실험 플레이가 이미 실행 중입니다."; return false
	if value.get("navigation_profile") in [OPTIONS.SOURCE,OPTIONS.GENERIC]: return _open_source(value)
	# The old TWILIGHT Aden navigation (LEGACY profile over the removed
	# source84 field) is never opened (user rule 2026-12-08: original 523
	# maps only). A stored older preference still parses but cannot start.
	problem = "기존 TWILIGHT 통행은 사용하지 않습니다 · 원본 523 통행을 선택해 주세요."
	return false

func close(remember_disabled: bool = true) -> bool:
	problem=""
	if source_owned: return _close_source(remember_disabled)
	var saved: bool = true
	if remember_disabled:
		var options: Dictionary = OPTIONS.read()
		options.enabled = false
		saved = OPTIONS.write(options) == OK
		if not saved:problem="자동 시작 해제 설정을 저장하지 못했습니다."
	var world: Node = _world()
	if is_instance_valid(world) and is_instance_valid(_prior): world.set("field_renderer", _prior)
	if is_instance_valid(_renderer):
		_renderer.hide()
		_renderer.process_mode = Node.PROCESS_MODE_DISABLED
		_renderer.queue_free()
	if is_instance_valid(_prior):
		_prior.visible = _prior_visible
		_prior.process_mode = _prior_mode
	if is_instance_valid(_notice): _notice.queue_free()
	_renderer = null; _prior = null; _notice = null
	active = false
	return saved

func apply_options(value: Dictionary) -> bool:
	problem = ""
	var options: Dictionary = OPTIONS.validate(value)
	if not active or options.is_empty() or not options.enabled or options.navigation_profile != settings.navigation_profile:
		problem = "실행 중인 자체 통행 설정이 아닙니다."; return false
	# Changing resource roots requires a new validated entry, not an in-place swap.
	if options.raw_root != settings.raw_root or options.tile_root != settings.tile_root:
		problem = "원본 팩을 바꾸려면 실험 플레이를 종료해 주세요."; return false
	if settings.navigation_profile==OPTIONS.GENERIC:
		for key: String in ["source_manifest_sha256","tile_manifest_sha256","native_land_id"]:
			if options.get(key)!=settings.get(key): problem="지역과 원본 검증 정보를 바꾸려면 원문 플레이를 종료해 주세요."; return false
	if source_owned and (options.allowed_raw_words != settings.allowed_raw_words or options.portal_contract != settings.portal_contract or options.get("path_search_limit",8192)!=settings.get("path_search_limit",8192) or options.get("aden_inferred_placement_enabled",true)!=settings.get("aden_inferred_placement_enabled",true)):
		problem = "통행 및 경로 설정과 포탈 팩을 바꾸려면 원문 플레이를 종료해 주세요."; return false
	if source_owned and options.map_time_policy!=settings.get("map_time_policy",OPTIONS.OWN_MAP_TIME):
		problem="맵 시간정책을 바꾸려면 원문 플레이를 종료해 주세요.";return false
	if source_owned and options.map_open_policy!=settings.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1):
		problem="맵 개방정책을 바꾸려면 원문 플레이를 종료해 주세요.";return false
	if source_owned: options.source_position = _source_checkpoint().source_position
	var previous_delta := Vector2(settings.offset_x, settings.offset_y)
	if not bool(_renderer.call("set_visual_delta", Vector2(options.offset_x, options.offset_y))):
		problem = str(_renderer.get("problem"))
		if problem.is_empty(): problem = "현재 영역에 표시 보정을 적용할 수 없습니다."
		return false
	if OPTIONS.write(options) != OK:
		_renderer.call("set_visual_delta", previous_delta)
		problem = "표시 보정을 저장하지 못했습니다. 이전 보정을 유지합니다."
		return false
	settings = options
	return true

func apply_static_spr_options(value: Dictionary) -> bool:
	problem=""
	var checked: Dictionary=STATIC_SPR.validate(value)
	if checked.is_empty():problem="정적 SPR 설정 형식이 올바르지 않습니다.";return false
	if _source_travel_busy or saving_prior_snapshot:
		problem="맵 이동 또는 저장이 끝난 뒤 SPR 설정을 적용해 주세요.";return false
	if not active:
		if STATIC_SPR.save_options(checked)!=OK:problem="SPR 설정을 저장하지 못했습니다.";return false
		return true
	var world: Node=_world()
	if not is_instance_valid(world) or not is_instance_valid(_renderer) or world.get("field_renderer")!=_renderer or not _renderer.has_method("prepare_static_spr_options") or not _renderer.has_method("commit_static_spr_options"):
		problem="현재 지도 표시 소비자가 바뀌어 SPR 설정을 적용하지 않았습니다.";return false
	_source_travel_busy=true
	var prepared: Dictionary=_renderer.call("prepare_static_spr_options",checked)
	if not prepared.get("ok",false):
		problem=str(prepared.get("problem","SPR 원문 소비자를 연결하지 못했습니다."))
		_source_travel_busy=false;return false
	if STATIC_SPR.save_options(checked)!=OK:
		if is_instance_valid(prepared.get("candidate")):prepared.candidate.free()
		problem="SPR 설정을 저장하지 못해 기존 표시를 유지합니다."
		_source_travel_busy=false;return false
	_renderer.call("commit_static_spr_options",prepared)
	_source_travel_busy=false
	return true

func metrics() -> Dictionary:
	var result: Dictionary=_renderer.call("frame_metrics") if active and is_instance_valid(_renderer) else {}
	result["own_map_time"]=_last_map_time.duplicate(true)
	result["own_map_time_active"]=_map_time!=null and _map_time.active()
	result["map_open_policy"]=settings.get("map_open_policy",OPTIONS.OWN_ALWAYS_OPEN_V1)
	result["entry_recovery"]=entry_recovery.duplicate(true)
	result["position_recoveries"]=int(_renderer.get("position_recoveries")) if active and is_instance_valid(_renderer) and _renderer.get("position_recoveries")!=null else 0
	result["last_position_recovery"]=last_position_recovery.duplicate(true)
	if active and source_owned and settings.get("navigation_profile")==OPTIONS.GENERIC and _map_time!=null:
		if _always_open(settings):result.own_map_time=_always_open_quote()
		else:
			var groups: Dictionary=_time_groups(_active_entry_context)
			if groups.get("ok",false):result.own_map_time=_map_time.quote(groups.groups,_session_condition_identity.get("server_profile",{}))
	return result

func _renderer_problem(message: String, sender: FieldRenderer) -> void:
	_deferred_return.call_deferred(message, sender.get_instance_id())

func _deferred_return(message: String, sender_id: int) -> void:
	var world: Node = _world()
	if active and is_instance_valid(_renderer) and sender_id == _renderer.get_instance_id() and is_instance_valid(world): world.call("close_current523_aden_play", false, message)

func _build_notice(world: Node) -> void:
	_notice = CanvasLayer.new()
	_notice.name = "Current523AdenPlayNotice"
	_notice.layer = 18
	world.add_child(_notice)
	var row := HBoxContainer.new()
	# Left column under the original buff strip (MainScene BuffLayout, down to
	# y 144 of its 675 = 153 here): this return control, then the boss-skill
	# button (patch523_npc_panel LEFT_COLUMN_SECOND_Y), never under a buff.
	row.position = Vector2(12, 154)
	row.add_theme_constant_override("separation", 12)
	_notice.add_child(row)
	# Development status text (map name, rule notes, spawn counts) is not shown
	# over the game screen; only the return control remains.
	var over_host: bool = source_owned and HOST.is_host(_prior_world.get("field"))
	var button: Button = UI.button(START_VILLAGE.NAME + "로" if over_host else "기존 지도로 복귀", _return_pressed, Vector2(150, 42))
	button.name = "ReturnFromAdenPlayButton"
	row.add_child(button)

func _spawn_notice_line() -> String:
	if spawn_summary.is_empty(): return "몬스터: 없음"
	if not bool(spawn_summary.get("ok",false)):
		return "몬스터: 출현 정의 팩 없음 (patch523-world-links 설치 필요)"
	if int(spawn_summary.get("regions",0))>0 and int(spawn_summary.get("registered",0))==0:
		return "몬스터: 원문 구역 %d곳 · 현재523 원본 몬스터 연결 없음 (구형 팩은 사용하지 않음)" % int(spawn_summary.get("regions",0))
	return "몬스터: 원문 구역 %d곳 중 %d곳 사용 가능 · 보스 %d · 마리 수는 자체 정책 · 리스폰은 기존 규칙" % [int(spawn_summary.get("regions",0)),int(spawn_summary.get("registered",0)),int(spawn_summary.get("bosses",0))]

func _return_pressed() -> void:
	var world: Node = _world()
	if not is_instance_valid(world): return
	if source_owned and HOST.is_host(_prior_world.get("field")):
		# Over the 523 host there is no older map to return to: go to the start village (Giran).
		# With the loading screen every other trip shows: the destination's
		# ground is ready when it opens.
		if preload("res://scripts/boot/dungeon_loading.gd").busy(world): return
		var result: Dictionary = await world.call("_run_teleport_preparation",Callable(world,"return_current523_source_to_aden_loading"))
		if not result.get("ok", false) and is_instance_valid(world.get("hud")): world.hud.show_message(str(result.get("reason", "지금은 귀환할 수 없습니다")))
		return
	world.call("close_current523_aden_play")


## {kind: remaining seconds} of the player's own Halphas conditions, or {}.
func _player_own_conditions(world: Node) -> Dictionary:
	var star: Variant = world.get("halphas_star")
	if star == null or star.get("combat") == null or not star.combat.has_method("export_player"): return {}
	var own: Dictionary = star.combat.export_player()
	for kind: Variant in own.keys():
		if float(own[kind]) <= 0.0: own.erase(kind)
	return own

func _restore_player_own_conditions(world: Node, own: Dictionary) -> void:
	if own.is_empty(): return
	var combat: Variant = world.halphas_star.combat
	combat.pending_player = own.duplicate()
	combat.restore_player()

func _open_source(value: Dictionary) -> bool:
	var world: Node = _world()
	var options: Dictionary = OPTIONS.validate(value)
	if world == null or options.is_empty() or not options.enabled:
		problem = "원문 플레이 설정이 올바르지 않습니다."; return false
	if bool(world.get("current523_aden_review_active")) or str(world.get("active_map_id")) != "aden_world":
		problem = "아덴에서 원문 검토를 닫은 뒤 시작해 주세요."; return false
	var prior_field: Variant = world.get("field_map")
	var prior_renderer: Variant = world.get("field_renderer")
	if not prior_field is OriginalPlayableField or not is_instance_valid(prior_renderer) or not is_instance_valid(world.get("player")):
		problem = "복귀할 지도와 캐릭터를 확인하지 못했습니다."; return false
	var generic: bool=options.navigation_profile==OPTIONS.GENERIC
	var catalog: RefCounted=_catalog_for(options) if generic else null
	if generic and catalog==null: return false
	var script: Script = load("res://scripts/maps/current523_source_field.gd" if generic else "res://scripts/maps/current523_aden_source_field.gd")
	var proposed: OriginalPlayableField = script.new()
	var interpretation: Dictionary={"attribute_rule":str(options.get("attribute_rule","client523_attr_bit0")),"allowed_raw_words":options.allowed_raw_words,"path_search_limit":options.get("path_search_limit",8192),"aden_inferred_placement_enabled":options.get("aden_inferred_placement_enabled",true)}
	var configured: bool=proposed.call("configure_verified_catalog",catalog,options.source_manifest_sha256,options.native_land_id,interpretation) if generic else proposed.call("configure_current523",options.raw_root,interpretation)
	if not configured:
		problem = str(proposed.get("problem")); proposed.close(); return false
	var source_position: Array = options.source_position
	if generic and source_position.is_empty() and HOST.is_host(prior_field) and int(options.native_land_id)==HOST.ADEN_LAND:
		# A fresh install over the 523 host Aden: the host is the same Land and
		# coordinate system, so its current point is the entry point.
		source_position = prior_field.coordinates.source_components(world.player.global_position)
	if generic and source_position.is_empty():
		problem="선택한 논리 Land의 원문 입장 좌표를 지정해 주세요. 다른 지도의 좌표를 재사용하지 않습니다."; proposed.close(); return false
	if source_position.is_empty(): source_position = prior_field.coordinates.source_components(world.player.global_position)
	var position: Vector2 = proposed.coordinates.components_to_world(source_position)
	entry_recovery = {}
	if not proposed.point_clear(position,4):
		# A saved/relocated spot on a blocked cell: start on the nearest clear
		# cell (else the Giran village return point) instead of staying on the old map.
		var recovered: Dictionary = _entry_recovery_point(proposed,position,int(options.native_land_id),Callable())
		if not recovered.get("ok",false):
			problem = "선택한 원문 위치와 주변 %d칸에 통행 가능한 셀이 없습니다." % RENDERER.RECOVERY_RADIUS_CELLS; proposed.close(); return false
		position = recovered.position; source_position = proposed.coordinates.source_components(position)
		entry_recovery = recovered
	var entry_context: Dictionary={}
	var actor_state: Dictionary={}
	if generic:
		actor_state=_actor_state(world,options)
		var entry_cell: Vector2i=proposed.world_to_cell(position)+proposed.coordinates.origin
		entry_context=_entry_context(int(options.native_land_id),str(proposed.get("source_asset")),entry_cell,actor_state,str(options.map_time_policy))
		if not str(entry_context.get("source_travel_hold","missing")).is_empty():
			problem="선택한 지역의 원문 조건 보류: "+str(entry_context.get("source_travel_hold"));proposed.close();return false
	proposed.data.spawn_position = [position.x,position.y]
	var tiles: RefCounted=_tiles_for(options) if generic else null
	if generic and tiles==null: proposed.close(); return false
	var actor_position: Vector2 = world.player.global_position
	var camera: Camera2D = world.player.camera
	var old_camera: Dictionary = {"left":camera.limit_left,"top":camera.limit_top,"right":camera.limit_right,"bottom":camera.limit_bottom}
	# Validate presentation at the proposed source position before publishing state.
	world.player.global_position = position
	camera.limit_left = floori(proposed.bounds.position.x); camera.limit_top = floori(proposed.bounds.position.y)
	camera.limit_right = ceili(proposed.bounds.end.x); camera.limit_bottom = ceili(proposed.bounds.end.y)
	camera.reset_smoothing(); camera.force_update_scroll()
	var candidate = RENDERER.new()
	candidate.name = "Current523AdenSourceRenderer"
	candidate.process_mode = Node.PROCESS_MODE_DISABLED; candidate.hide()
	world.add_child(candidate)
	var valid: bool = candidate.try_configure(proposed,world.player,options.raw_root,options.tile_root,Vector2(options.offset_x,options.offset_y),str(options.get("tile_manifest_sha256","")),catalog,tiles)
	if not valid and generic and str(candidate.problem) in [RENDERER.POSITION_SCOPE_PROBLEM,RENDERER.POSITION_ENTRY_PROBLEM]:
		# Clear but outside the painted coverage: retry once on the nearest point
		# the candidate's own coverage accepts.
		var covered: Dictionary = _entry_recovery_point(proposed,position,int(options.native_land_id),candidate.support_world_point)
		candidate.queue_free()
		candidate = RENDERER.new()
		candidate.name = "Current523AdenSourceRenderer"
		candidate.process_mode = Node.PROCESS_MODE_DISABLED; candidate.hide()
		world.add_child(candidate)
		if covered.get("ok",false):
			position = covered.position; source_position = proposed.coordinates.source_components(position)
			proposed.data.spawn_position = [position.x,position.y]
			entry_recovery = covered
			world.player.global_position = position
			camera.reset_smoothing(); camera.force_update_scroll()
			valid = candidate.try_configure(proposed,world.player,options.raw_root,options.tile_root,Vector2(options.offset_x,options.offset_y),str(options.get("tile_manifest_sha256","")),catalog,tiles)
		else:
			candidate.problem = "원문 표시 영역 안에서 통행 가능한 시작 위치를 찾지 못했습니다."
	world.player.global_position = actor_position
	camera.limit_left = old_camera.left; camera.limit_top = old_camera.top; camera.limit_right = old_camera.right; camera.limit_bottom = old_camera.bottom
	camera.reset_smoothing(); camera.force_update_scroll()
	if not valid:
		problem = candidate.problem; candidate.queue_free(); proposed.close(); return false
	if not entry_recovery.is_empty(): print("CURRENT523_ENTRY_POSITION_RECOVERED ", JSON.stringify({"land":int(options.native_land_id),"kind":entry_recovery.get("kind",""),"to":[position.x,position.y],"source_position":source_position,"ring":entry_recovery.get("ring",-1)}))
	if generic:
		actor_state=_actor_state(world,options)
		entry_context=_entry_context(int(options.native_land_id),str(proposed.get("source_asset")),proposed.world_to_cell(position)+proposed.coordinates.origin,actor_state,str(options.map_time_policy))
		if not _prepare_map_session(entry_context,actor_state):candidate.queue_free();proposed.close();return false
	options.source_position = source_position
	var previous_options: Dictionary=OPTIONS.read()
	if OPTIONS.write(options) != OK:
		problem = "원문 플레이 설정을 저장하지 못했습니다."; candidate.queue_free(); proposed.close(); return false
	if generic and not _switch_map_session(int(options.native_land_id),entry_context,actor_state,previous_options):
		candidate.queue_free();proposed.close();return false
	_prior = prior_renderer; _prior_visible = _prior.visible; _prior_mode = _prior.process_mode
	_prior_world = {"field":prior_field,"physics":world.field_physics,"position":actor_position,"world_size":world.world_size,"astar":world.astar,"camera":old_camera,"physics_layer":world.field_physics.collision_layer if is_instance_valid(world.field_physics) else 0,"physics_mode":world.field_physics.process_mode if is_instance_valid(world.field_physics) else Node.PROCESS_MODE_INHERIT}
	_source_field = proposed
	if is_instance_valid(world.field_physics):
		world.field_physics.collision_layer = 0
		world.field_physics.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [world.monsters_root,world.field_population,world.field_population.boss_hud]:
		if not is_instance_valid(node): continue
		_paused_nodes.append({"node":node,"mode":node.process_mode,"visible":bool(node.get("visible")) if node is CanvasItem or node is CanvasLayer else false})
		node.process_mode = Node.PROCESS_MODE_DISABLED
		if node is CanvasItem or node is CanvasLayer: node.set("visible",false)
	world.ground_loot.hide_map()
	world.loot_pickup.map_changed()
	world.manual_route_pending_target = Vector2.INF
	# The player's own Halphas conditions (암흑/동빙 · 자체, saved with the game)
	# belong to the player, not to the map: a save reload restores them before
	# this asynchronous original-map open, and its combat reset would drop them.
	var own_conditions: Dictionary = _player_own_conditions(world)
	# So does what the save restored of the player's own skills: a summon paid
	# for with materials, its shield and the absorb shields. Only when this open
	# puts a loaded character back on its saved spot; travel still ends them.
	var own_skills: Dictionary = world.original_skills.export_state() if world.original_skills != null and int(options.native_land_id) == _resume_land else {}
	world._clear_combat_actions(); world._clear_skill_charge()
	if is_instance_valid(world.world_interactions):
		world.world_interactions.cancel_gesture(); world.world_interactions.clear_selection()
	world.player.clear_click_path(); world.player.set_touch_vector(Vector2.ZERO); world.player.velocity = Vector2.ZERO
	world.player.set_auto_enabled(false)
	world.selected_monster = null; world.auto_target = null; world.pending_ground_pickup = null
	_restore_player_own_conditions(world, own_conditions)
	_prior.hide(); _prior.process_mode = Node.PROCESS_MODE_DISABLED
	world.field_map = proposed; world.world_size = proposed.bounds.size; world.astar = proposed.astar
	world.player.global_position = position
	camera.limit_left = floori(proposed.bounds.position.x); camera.limit_top = floori(proposed.bounds.position.y)
	camera.limit_right = ceili(proposed.bounds.end.x); camera.limit_bottom = ceili(proposed.bounds.end.y)
	camera.reset_smoothing(); camera.force_update_scroll()
	_source_physics = proposed.build_physics(world); world.field_physics = _source_physics
	_renderer = candidate; world.field_renderer = candidate
	settings = options; source_owned = true; active = true
	_wire_renderer(candidate)
	candidate.process_mode = Node.PROCESS_MODE_INHERIT; candidate.show()
	world.field_minimap.configure(world,proposed)
	_attach_source_population(world,proposed)
	if not own_skills.is_empty(): world.original_skills.import_state(own_skills)
	world.region_id=""
	world.hud.set_map_name(str(proposed.data.map_name))
	_build_notice(world)
	_load_portals()
	if world.has_method("_refresh_regional_return_slots"):world.call("_refresh_regional_return_slots")
	if generic:_start_map_time_monitor(world)
	# Every failure exit precedes this point, so rollback keeps the live renderer.
	_release_prior_renderer(world)
	return true

## Identity of a field renderer as its owner sees it.
static func renderer_signature(renderer: Node) -> Dictionary:
	return {"script":renderer.get_script(),"name":str(renderer.name),"index":renderer.get_index() if renderer.get_parent()!=null else -1,
		"visible":bool(renderer.get("visible")),"process_mode":renderer.process_mode,"visual_mode":str(renderer.get("visual_mode")),
		"debug_collision":renderer.get("debug_collision")==true,"png_review_active":renderer.get("png_review_active")==true}

func _release_prior_renderer(world: Node) -> void:
	_prior_released = {}
	if not release_prior_renderer or not is_instance_valid(_prior) or _prior.get_parent()!=world or world.get("field_renderer")==_prior: return
	var record: Dictionary = renderer_signature(_prior)
	# The state it returns to, not the hidden/disabled state it has right now.
	record.visible = _prior_visible; record.process_mode = _prior_mode
	world.remove_child(_prior)
	_prior.queue_free()
	_prior = null
	_prior_released = record
	prior_renderer_report = {"released":true,"rebuilt":false,"mismatch":[]}

## Rebuilds the released renderer on the restored host field, with the factory
## `_set_map` uses. Null when none was made; a failure reopens the map later.
func _rebuild_prior_renderer(world: Node) -> FieldRenderer:
	var record: Dictionary = _prior_released
	_prior_released = {}
	var report: Dictionary = {"released":true,"rebuilt":false,"mismatch":[]}
	prior_renderer_report = report
	if bool(world.get("current523_prior_rebuild_suppressed")) or not world.is_inside_tree() or world.is_queued_for_deletion():
		report.skipped = "the caller releases the map"; return null
	var field: Variant = world.get("field_map")
	var made: Dictionary = world.call("_new_field_renderer", field) if field is PlayableField and world.has_method("_new_field_renderer") else {}
	var renderer: Variant = made.get("renderer")
	if made.get("abort", true) or not renderer is FieldRenderer or not is_instance_valid(renderer):
		report.failed = "renderer factory"
		problem += (" · " if not problem.is_empty() else "") + "기존 지도 표시를 다시 만들지 못해 지도를 다시 엽니다."
		_reopen_after_failed_rebuild.call_deferred(str(world.get("active_map_id")))
		return null
	world.call("_mount_field_renderer", renderer, field)
	if str(renderer.name) != record.name: renderer.name = record.name
	if renderer.get_parent() == world and int(record.index) >= 0: world.move_child(renderer, mini(int(record.index), world.get_child_count()-1))
	renderer.set_visual_mode(str(world.call("_saved_visual_mode")))
	var now: Dictionary = renderer_signature(renderer)
	if now.debug_collision != record.debug_collision: renderer.set_visual_mode("collision" if record.debug_collision else record.visual_mode)
	elif now.visual_mode != record.visual_mode: renderer.set_visual_mode(record.visual_mode)
	renderer.visible = record.visible; renderer.process_mode = record.process_mode
	renderer.refresh_visible()
	now = renderer_signature(renderer)
	for key: String in record:
		if now[key] != record[key]: report.mismatch.append(key)
	report.rebuilt = true
	return renderer

## Wires a 523 renderer to this owner: safe return on real failures, and
## position recovery (nearest clear cell, else village) on position problems.
func _wire_renderer(candidate: Node) -> void:
	candidate.safe_return_requested.connect(_renderer_problem.bind(candidate))
	if candidate.has_signal("actor_position_recovered"):
		candidate.set("recovery_fallback",_recovery_fallback_point)
		candidate.actor_position_recovered.connect(_position_recovered)

## Village fallback when no clear cell is near the actor: the Giran village
## return point on Land 4, else this Land's arrival point.
func _recovery_fallback_point() -> Variant:
	if _source_field == null: return null
	if int(settings.get("native_land_id",-1)) == HOST.ADEN_LAND and _source_field.has_method("source_cell_info"):
		var landing: Dictionary = _village_return_point(_source_field,int(settings.get("aden_return_radius",8)))
		if landing.get("ok",false): return landing.position
	var spawn: Variant = _source_field.data.get("spawn_position",[])
	if spawn is Array and (spawn as Array).size() == 2: return Vector2(float(spawn[0]),float(spawn[1]))
	return null

func _entry_recovery_point(proposed: OriginalPlayableField, position: Vector2, land_id: int, accept: Callable) -> Dictionary:
	if proposed.has_method("nearest_clear_point"):
		var near: Dictionary = proposed.call("nearest_clear_point",position,RENDERER.RECOVERY_RADIUS_CELLS,accept)
		if near.get("ok",false): near["kind"] = "nearest_clear_cell"; return near
	if land_id == HOST.ADEN_LAND and proposed.has_method("source_cell_info"):
		var landing: Dictionary = _village_return_point(proposed,int(settings.get("aden_return_radius",8)))
		if landing.get("ok",false) and (not accept.is_valid() or bool(accept.call(landing.position))): landing["kind"] = "village_return"; return landing
	return {"ok":false}

func _position_recovered(detail: Dictionary) -> void:
	last_position_recovery = detail.duplicate(true)
	var world: Node = _world()
	var now: int = Time.get_ticks_msec()
	if not is_instance_valid(world) or now - _last_recovery_notice_msec < 5000: return
	_last_recovery_notice_msec = now
	var hud: Variant = world.get("hud")
	if is_instance_valid(hud) and hud.has_method("show_message"):
		hud.call("show_message","통행할 수 없는 위치라 " + ("마을로 이동했습니다." if detail.get("kind") == "village_return" else "가장 가까운 통행 가능 위치로 옮겼습니다."))

func _reopen_after_failed_rebuild(map_id: String) -> void:
	var world: Node = _world()
	if active or not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion(): return
	if is_instance_valid(world.get("field_renderer")) or str(world.get("active_map_id")) != map_id: return
	world.call("_set_map", map_id, true)

## Travel lets the old Land go over the next frames (left_land_release.gd).
const LEFT_LAND = preload("res://scripts/maps/left_land_release.gd")
## Test switch: false frees it all in the arrival's frame, as before.
var release_over_frames: bool = true
func _left_land(world: Node) -> Node:
	var found: Node = world.get_node_or_null("LeftLandRelease")
	if found == null:
		found = LEFT_LAND.new()
		world.add_child(found)
	return found

func _clear_source_actors(world: Node, travels: bool = false) -> void:
	world.selected_monster = null; world.auto_target = null
	if is_instance_valid(_source_population): _source_population.configure(world,null)
	if is_instance_valid(_town_npc_bodies): _town_npc_bodies.configure(world,null)
	if is_instance_valid(_source_monsters):
		for child: Node in _source_monsters.get_children():
			# AI users are their service's: it looks for them by their object.
			if travels and release_over_frames and child is TwilightMonster and not child.get_meta("is_player_combatant", false) and not child.is_queued_for_deletion():
				_left_land(world).take_actor(child)
				continue
			_source_monsters.remove_child(child); child.queue_free()

func _attach_source_population(world: Node, field: OriginalPlayableField) -> void:
	if not is_instance_valid(world) or field == null: return
	if not is_instance_valid(_source_monsters):
		_host_monsters = world.monsters_root; _host_population = world.field_population
		_source_monsters = Node2D.new()
		_source_monsters.name = "Current523SourceMonsters"
		_source_monsters.y_sort_enabled = true
		_source_monsters.z_index = _host_monsters.z_index
		world.add_child(_source_monsters)
		world.move_child(_source_monsters, _host_monsters.get_index()+1)
		# Original town NPC bodies: Y-sorted with the player and monsters but
		# never part of monsters_root (not targetable, not attackable).
		_town_npc_bodies = TOWN_NPC_BODIES.new()
		_town_npc_bodies.name_coverage_changed.connect(_set_town_name_coverage)
		_town_npc_bodies.z_index = _host_monsters.z_index
		world.add_child(_town_npc_bodies)
		world.move_child(_town_npc_bodies, _source_monsters.get_index()+1)
		_source_population = SOURCE_POPULATION.new()
		_source_population.name = "Current523SourcePopulation"
		# Existing boss rule: wall-clock deadlines kept in the save. Share the
		# saved original-world director; source keys ("current523…:m523:boss:N")
		# never collide with host boss keys, and the paused host does not tick it.
		var saved_population: Variant = world.get("original_population")
		if saved_population is FieldPopulation and saved_population.boss_director != null:
			_source_population.boss_director = saved_population.boss_director
		world.add_child(_source_population)
		world.monsters_root = _source_monsters; world.field_population = _source_population
	else:
		var cleared: int = FRAME_HITCH.now()
		_clear_source_actors(world, true)
		FRAME_HITCH.detail("land.clear_actors", cleared)
	var mark: int = FRAME_HITCH.now()
	spawn_summary = SOURCE_SPAWNS.apply(field,null,_aden_regions)
	mark = FRAME_HITCH.detail_next("land.source_spawns", mark)
	# Original 523 town NPCs of this Land (talk: original NpcDialogue_All).
	spawn_summary["town_npcs"] = TOWN_NPCS.apply(field,_aden_town)
	set_npc_names_visible(world.get("npc_names_visible") != false)
	if is_instance_valid(_town_npc_bodies): _town_npc_bodies.configure(world,field)
	mark = FRAME_HITCH.detail_next("land.town_npcs", mark)
	# Entering a character: the spawn contexts are built, and the bodies read
	# next would stand on top of the tables they were built from.
	if world.get("_boot_loading_finished") == false: PORTAL_DEF.release_caches()
	_source_population.configure(world,field)
	spawn_summary.merge(_source_population.source_metrics(),true)
	mark = FRAME_HITCH.detail_next("land.population", mark)
	# Drops on a source field stay on that field's own map identity.
	_adopt_host_floor(world,field)
	world.ground_loot.activate(str(field.data.map_id))
	world.loot_pickup.map_changed()
	FRAME_HITCH.detail("land.ground_loot", mark)

## Floor records placed on the 523 host Aden (HOST.MAP_ID) while no Land was
## attached belong to Land 4: the host is the same original Land. A reload
## (_load_game -> _set_map) activates the floor on the host id and this play
## mode resumes only afterwards (deferred), so a drop made in between was kept
## under the host id and never shown or collectable on the live field
## (2026-12-10). Entering Land 4 moves them, with their host position
## converted through the original source coordinates, onto this field's id.
func _adopt_host_floor(world: Node, field: OriginalPlayableField) -> int:
	var host_field: Variant = _prior_world.get("field")
	if int(field.data.get("source_land_id",-1)) != HOST.ADEN_LAND or not HOST.is_host(host_field): return 0
	var to_field := func(point: Vector2) -> Vector2: return field.coordinates.components_to_world(host_field.coordinates.source_components(point))
	return world.ground_loot.rebind_map(HOST.MAP_ID,str(field.data.map_id),to_field)

func set_npc_names_visible(enabled: bool) -> void:
	if is_instance_valid(_renderer): _renderer.set_npc_names_visible(enabled)
	if is_instance_valid(_town_npc_bodies): _town_npc_bodies.set_npc_names_visible(enabled)

func _set_town_name_coverage(id: String, covered: bool) -> void:
	if is_instance_valid(_renderer): _renderer.set_town_name_coverage(id,covered)

func _detach_source_population(world: Node) -> void:
	_aden_regions.clear()
	_aden_town.clear()
	if is_instance_valid(world) and is_instance_valid(_source_monsters):
		_clear_source_actors(world)
		if world.monsters_root == _source_monsters and is_instance_valid(_host_monsters): world.monsters_root = _host_monsters
		if world.field_population == _source_population and is_instance_valid(_host_population): world.field_population = _host_population
		world.pending_ground_pickup = null
		world.loot_pickup.map_changed()
	if is_instance_valid(_source_population): _source_population.queue_free()
	if is_instance_valid(_source_monsters): _source_monsters.queue_free()
	if is_instance_valid(_town_npc_bodies): _town_npc_bodies.clear(); _town_npc_bodies.queue_free()
	_town_npc_bodies = null
	_source_population = null; _source_monsters = null; _host_population = null; _host_monsters = null

func source_spawn_metrics() -> Dictionary:
	var result: Dictionary = spawn_summary.duplicate(true)
	if is_instance_valid(_source_population): result.merge(_source_population.source_metrics(),true)
	if is_instance_valid(_town_npc_bodies): result["town_npc_bodies"] = _town_npc_bodies.metrics()
	return result

func _close_source(remember_disabled: bool) -> bool:
	var world: Node = _world()
	var saved: bool = true
	if is_instance_valid(_map_time_timer):
		_map_time_timer.stop();_map_time_timer.queue_free();_map_time_timer=null
	if _map_time!=null and _map_time.active():
		_last_map_time=_map_time.end_session()
		if not _last_map_time.get("ok",false):
			saved=false;problem="기존 지도로 복귀했지만 맵 시간 종료 저장이 실패했습니다. 남은 세션은 보수적으로 복구합니다."
	_active_entry_context.clear();_session_condition_identity.clear()
	if remember_disabled:
		var options: Dictionary = _source_checkpoint()
		options.enabled = false
		var options_saved: bool=OPTIONS.write(options)==OK
		if not options_saved:problem+=(" · " if not problem.is_empty() else "")+"자동 시작 해제 설정을 저장하지 못했습니다."
		saved = options_saved and saved
	if is_instance_valid(_renderer):
		_renderer.hide(); _renderer.process_mode = Node.PROCESS_MODE_DISABLED; _renderer.queue_free()
	if is_instance_valid(_source_physics):
		_source_physics.collision_layer = 0; _source_physics.queue_free()
	_detach_source_population(world)
	if is_instance_valid(world) and not _prior_world.is_empty():
		# Source fields share the preserved host map ID; it cannot invalidate
		# a held pointer by itself when returning to another field/camera.
		if is_instance_valid(world.world_interactions): world.world_interactions.cancel_gesture()
		world.field_map = _prior_world.field; world.field_physics = _prior_world.physics
		world.world_size = _prior_world.world_size; world.astar = _prior_world.astar
		world.player.global_position = _prior_world.position
		world.player.clear_click_path(); world.player.set_touch_vector(Vector2.ZERO); world.player.velocity = Vector2.ZERO
		var camera: Camera2D = world.player.camera
		camera.limit_left = _prior_world.camera.left; camera.limit_top = _prior_world.camera.top
		camera.limit_right = _prior_world.camera.right; camera.limit_bottom = _prior_world.camera.bottom
		camera.reset_smoothing(); camera.force_update_scroll()
		if is_instance_valid(world.field_physics):
			world.field_physics.collision_layer = _prior_world.physics_layer
			world.field_physics.process_mode = _prior_world.physics_mode
		if not _prior_released.is_empty(): _prior = _rebuild_prior_renderer(world)
		world.field_renderer = _prior
		if is_instance_valid(_prior): _prior.visible = _prior_visible; _prior.process_mode = _prior_mode
		for row: Dictionary in _paused_nodes:
			if not is_instance_valid(row.node): continue
			row.node.process_mode = row.mode
			if row.node is CanvasItem or row.node is CanvasLayer: row.node.set("visible",row.visible)
		world.ground_loot.activate(str(world.active_map_id))
		if world.is_inside_tree() and not world.is_queued_for_deletion():
			if world.field_population.get("field")==null and not HOST.is_host(world.field_map): world.field_population.configure(world,world.field_map)
			world.field_minimap.configure(world,world.field_map)
			world.region_id=""
			world.hud.set_map_name(str(world.field_map.region_at(world.player.global_position).get("name",world.active_map.get("name",""))))
	if _source_field != null: _source_field.close()
	if is_instance_valid(_notice): _notice.queue_free()
	_renderer = null; _source_physics = null; _source_field = null; _prior = null; _notice = null; _portals = null
	_prior_world.clear(); _paused_nodes.clear(); _prior_released = {}
	source_owned = false; active = false
	if is_instance_valid(world) and world.is_inside_tree() and not world.is_queued_for_deletion() and world.has_method("_refresh_regional_return_slots"):
		world.call("_refresh_regional_return_slots")
	return saved

func _source_checkpoint() -> Dictionary:
	var result: Dictionary = settings.duplicate(true)
	var world: Node = _world()
	if source_owned and is_instance_valid(world) and _source_field.walkable(world.player.global_position): result.source_position = _source_field.coordinates.source_components(world.player.global_position)
	return result

func save_source_progress(quiet: bool, collection_override: Dictionary) -> Error:
	# Existing progress commits through its original writer and spatial identity.
	# The source cursor is separate; it cannot overwrite the old map's coordinates.
	var world: Node = _world()
	var time_failed: bool=false
	if _map_time!=null and _map_time.active():
		if _always_open(settings):
			_last_map_time=_map_time.end_session()
			time_failed=not _last_map_time.get("ok",false)
		else:time_failed=not _map_time.pulse()
	var checkpoint: Dictionary = _source_checkpoint()
	var has_character_cursor: bool=world.has_method("character_cursor_snapshot") and world.has_method("set_character_cursor_snapshot")
	var prior_cursor: Dictionary = world.call("character_cursor_snapshot") if has_character_cursor else {}
	if source_owned and has_character_cursor:
		world.call("set_character_cursor_snapshot",{"native_land_id":int(checkpoint.get("native_land_id",4)),"source_position":checkpoint.get("source_position",[]).duplicate()})
	var position: Vector2 = world.player.global_position
	world.field_map = _prior_world.field; world.field_physics = _prior_world.physics; world.field_renderer = _prior
	world.player.global_position = _prior_world.position
	saving_prior_snapshot = true
	var result: Error = world.call("_save_game",quiet,collection_override)
	saving_prior_snapshot = false
	if result!=OK and has_character_cursor: world.call("set_character_cursor_snapshot",prior_cursor)
	world.field_map = _source_field; world.field_physics = _source_physics; world.field_renderer = _renderer
	world.player.global_position = position
	if result == OK:
		if OPTIONS.write(checkpoint) == OK: settings = checkpoint
		else:
			problem = "진행도는 저장했지만 원문 위치 설정은 저장하지 못했습니다."
			world.hud.show_message(problem)
	if time_failed and is_instance_valid(_renderer):
		# The item/progression transaction keeps its actual result; a time-ledger
		# error cannot turn a committed transaction into a refundable failure.
		_renderer_problem("맵 시간 차감을 저장할 수 없어 기존 지도로 복귀합니다.",_renderer)
	# Never report an already committed item transaction as failed: callers could refund twice.
	return result

func _load_portals() -> void:
	if settings.navigation_profile==OPTIONS.GENERIC or settings.portal_contract.is_empty(): return
	var script: Script = load("res://scripts/maps/current523_aden_source_portals.gd")
	if script == null: return
	var catalog: RefCounted = script.new()
	if catalog.call("load_contract",settings.portal_contract): _portals = catalog
	else: problem = str(catalog.get("problem"))

func portal_evidence() -> Array:
	if source_owned and settings.navigation_profile==OPTIONS.GENERIC:
		if _source_portal_provider==null: return []
		var rows: Variant=_source_portal_provider.call("portal_evidence_for_land",int(settings.native_land_id),str(_source_field.get("source_asset")))
		if not rows is Array: return []
		var result: Array=[]
		for row: Variant in rows:
			if not row is Dictionary or not SOURCE_TRAVEL._uint(row.get("ID"),2147483647): continue
			var id: int=int(row.ID)
			var context: Dictionary=portal_context(id)
			if not context.has("Portal") or not context.has("TargetTerritory"): continue
			var portal: Dictionary=context.Portal
			var territory: Dictionary=context.TargetTerritory
			if int(portal.get("ID",-1))!=id or int(portal.get("SourceLandID",-1))!=int(settings.native_land_id): continue
			var point: Variant=null
			if territory.get("StartX")==territory.get("EndX") and territory.get("StartY")==territory.get("EndY"): point=[territory.StartX,territory.StartY]
			var inactive_names: Array[String]=[]
			for item: Dictionary in context.get("declared_inactive_restrictions",[]):
				var label: String=str(item.type.Name)+"=false"
				if not inactive_names.has(label): inactive_names.append(label)
			var level_notes: Array[String]=[]
			level_notes.append("수동 포탈 자체 비용: %d 아데나 · 원작 요금 아님"%int(settings.get("portal_fee_adena",OPTIONS.OWN_MANUAL_PORTAL_FEE_ADENA)))
			for condition: Dictionary in context.get("actor_level_conditions",[]):
				level_notes.append("%s %s=%d · 현재%d · %s"%[str(condition.get("side","")),str(condition.type.Name),int(condition.threshold),int(condition.actor_level),"충족" if bool(condition.fulfilled) else "미충족"])
			var calendar_notes: Array[String]=[]
			for condition: Dictionary in context.get("land_time_conditions",[]):
				var own_time: Dictionary=context.get("own_map_time",{})
				var calendar: Dictionary=condition.get("calendar",{})
				var group: Dictionary=calendar.get("group",{})
				var group_id: int=int(group.get("ID",-1))
				var remaining: Variant=own_time.get("group_remaining_ms",{}).get(str(group_id))
				var time_note: String="시간 소비 보류: "+str(own_time.get("reason","missing"))
				if context.get("map_open_policy")==OPTIONS.OWN_ALWAYS_OPEN_V1:time_note="상시 오픈 자체정책 · 기간·요일·대기·시간 한도 미적용"
				elif own_time.get("ok",false) and remaining!=null:time_note="자체 공유 한도 %.1f초 · 자동 초기화/충전 없음"%(float(remaining)/1000.0)
				calendar_notes.append("Land%d · 시간그룹%d 달력:%s · %s"%[int(condition.land_id),group_id,str(calendar.get("status","missing")),time_note])
			result.append({"declared_inactive_restrictions":inactive_names,"actor_level_notes":level_notes,"calendar_notes":calendar_notes,"configured_arrival_policy":settings.get("portal_landing_policy","EXACT_POINT_ONLY"),"target_declared_bounds":[territory.StartX,territory.StartY,territory.EndX,territory.EndY],"id":id,"source_position":[portal.SourceX,portal.SourceY],"landing_position":point,"target_land_id":territory.LandID,"activation_candidate":false,"activation_mode":"TWILIGHT_OWN_MANUAL_DECLARED_POINT_V1","definition_hold":context.get("source_travel_hold",""),"definition_owner":context.get("definition_owner","CALLER_SUPPLIED"),"navigation_ticket":_navigation_ticket_for_context(id,context),"native_m_rules_verified":false})
		return result
	var legacy: Array=[]
	if source_owned and _portals!=null:
		for row: Dictionary in _portals.call("portal_evidence"):legacy.append(_legacy_portal_fee_context(row))
	return legacy

func _legacy_portal_fee_context(value: Dictionary) -> Dictionary:
	var result: Dictionary=value.duplicate(true)
	result["own_portal_fee_adena"]=int(settings.get("portal_fee_adena",OPTIONS.OWN_MANUAL_PORTAL_FEE_ADENA))
	result["actor_level_notes"]=["수동 포탈 자체 비용: %d 아데나 · 원작 요금 아님"%result.own_portal_fee_adena]
	return result

func portal_context(id: int) -> Dictionary:
	if source_owned and settings.navigation_profile==OPTIONS.GENERIC:
		if _source_portal_provider==null: return {}
		var context: Variant
		var world: Node=_world()
		var actor_state: Dictionary=_actor_state(world)
		if _source_portal_provider.has_method("portal_context_for_actor_state") and is_instance_valid(world):
			context=_source_portal_provider.call("portal_context_for_actor_state",int(settings.native_land_id),str(_source_field.get("source_asset")),id,actor_state)
		elif _source_portal_provider.has_method("portal_context_for_actor") and is_instance_valid(world):
			# Authoritative current game state, never a level supplied by the UI.
			context=_source_portal_provider.call("portal_context_for_actor",int(settings.native_land_id),str(_source_field.get("source_asset")),id,world.get("level"))
		else:context=_source_portal_provider.call("portal_context_for_land",int(settings.native_land_id),str(_source_field.get("source_asset")),id)
		if context is Dictionary:
			context=_with_map_time_quote(context,actor_state)
			context["runtime_condition_identity"]=_condition_identity(actor_state)
		return context.duplicate(true) if context is Dictionary and _source_context_shape(context) else {}
	if source_owned and _portals!=null:
		var legacy: Dictionary=_portals.call("portal_context",id)
		return _legacy_portal_fee_context(legacy) if not legacy.is_empty() else {}
	return {}

func use_source_portal(id: int) -> bool:
	if source_owned and settings.navigation_profile==OPTIONS.GENERIC: return _use_generic_source_portal(id)
	var world: Node = _world()
	problem = ""
	if not source_owned or not active or _portals == null:
		problem = "검증된 원문 포탈 팩이 없습니다."; return false
	if int(world.hp)<=0 or world.player.movement_locked or world.player.auto_enabled or world.player.is_stunned() or world.player.is_held() or world.player.is_feared() or not world.charge_skill.is_empty():
		problem = "현재 이동 상태에서는 포탈을 사용할 수 없습니다."; return false
	if float(world.portal_cooldown)>0:
		problem = "이동 직후에는 잠시 뒤 다시 사용해 주세요."; return false
	var source: Vector2i = _source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
	var target: Dictionary = _portals.call("activation_target",id,source,_source_field)
	if not target.get("ok",false):
		var reasons: Dictionary = {"portal_contract_unavailable":"포탈 계약이 없습니다.","portal_endpoint_evidence_incomplete":"원문 출발·도착 근거 또는 대상 필드가 부족해 보류합니다.","actor_not_at_declared_portal":"선언된 포탈 출발 셀에서 사용해 주세요.","source_field_unavailable":"원문 필드가 없습니다.","source_endpoint_blocked":"출발 셀이 자체 통행에서 차단됩니다.","target_endpoint_blocked":"도착 셀이 자체 통행에서 차단됩니다."}
		problem = str(reasons.get(str(target.get("reason")),"포탈의 양쪽 필드를 확인하지 못했습니다.")); return false
	var destination: Vector2i = target.target_position
	var prior_position: Vector2 = world.player.global_position
	var prior_options: Dictionary=OPTIONS.read()
	var quote: Dictionary=TRAVEL_PAYMENT.quote(world,int(settings.get("portal_fee_adena",OPTIONS.OWN_MANUAL_PORTAL_FEE_ADENA)))
	if not quote.get("ok",false):problem=str(quote.get("reason","이동 비용 보류"));return false
	world.player.global_position = _source_field.coordinates.to_world(Vector2(destination))
	world.player.camera.reset_smoothing(); world.player.camera.force_update_scroll()
	_renderer.refresh_visible()
	if not str(_renderer.get("problem")).is_empty():
		world.player.global_position = prior_position
		world.player.camera.reset_smoothing(); world.player.camera.force_update_scroll()
		problem = "포탈 도착 화면을 확인하지 못해 출발 위치를 보존합니다."; return false
	var checkpoint: Dictionary=_source_checkpoint()
	if OPTIONS.write(checkpoint)!=OK:
		world.player.global_position=prior_position
		world.player.camera.reset_smoothing();world.player.camera.force_update_scroll();_renderer.refresh_visible()
		problem="목적지 위치를 저장하지 못해 이동 비용을 쓰지 않았습니다.";return false
	if not quote.changes.is_empty():
		var payment: Dictionary=TRAVEL_PAYMENT.commit(world,quote.changes)
		if not payment.get("ok",false):
			problem=str(payment.get("reason","이동 저장 실패"))
			if not payment.get("uncertain",false):
				world.player.global_position=prior_position
				world.player.camera.reset_smoothing();world.player.camera.force_update_scroll();_renderer.refresh_visible()
				if OPTIONS.write(prior_options)!=OK:_renderer_problem("포탈 저장 실패 후 위치 설정 복원이 미확정이라 안전 복귀합니다.",_renderer)
			return false
		world.set("gold",int(quote.changes.gold));world.call("publish_wallet_hud", "current523_aden_play_controller.use_source_portal")
	settings=checkpoint
	world.player.clear_click_path(); world.player.velocity = Vector2.ZERO; world.player.set_touch_vector(Vector2.ZERO)
	world.portal_cooldown = 2.0
	return true

func bind_source_portal_provider(provider: RefCounted, verified_manifest_sha256: String) -> bool:
	# The caller is PR230's verified definition loader, not arbitrary JSON input.
	# Comparing this pin does not authenticate an untrusted provider by itself.
	if _source_travel_busy: return false
	if active and source_owned and settings.get("navigation_profile")==OPTIONS.GENERIC:
		problem="원문 맵 세션을 종료한 뒤 정의 제공자를 변경해 주세요.";return false
	if provider==null:
		_portal_definition_generation+=1
		_source_portal_provider=null; return true
	if verified_manifest_sha256!=DEFINITION_PACK_SHA256 or not provider.has_method("portal_evidence_for_land") or not provider.has_method("portal_context_for_land"):
		problem="검증된 523 포탈 정의 제공자의 연결 계약이 필요합니다."; return false
	_source_portal_provider=provider
	_portal_definition_generation+=1
	return true

func portal_navigation_ticket(id: int) -> Dictionary:
	return _navigation_ticket_for_context(id,portal_context(id))

func _navigation_ticket_for_context(id: int, context: Dictionary) -> Dictionary:
	# Ephemeral UI request identity, never an admission/activation decision.
	var world: Node=_world()
	if not active or not source_owned or settings.get("navigation_profile")!=OPTIONS.GENERIC or _source_field==null or _source_portal_provider==null or not is_instance_valid(world): return {}
	if world.field_map!=_source_field or world.field_renderer!=_renderer or world.field_physics!=_source_physics: return {}
	if not _source_context_shape(context) or context.Portal.ID!=id or context.SourceLand!=_source_field.get("native_land") or context.Portal.SourceLandID!=context.SourceLand.ID: return {}
	return {"field_instance":_source_field.get_instance_id(),"definition_generation":_portal_definition_generation,"portal":context.Portal.duplicate(true),"source_manifest_sha256":settings.source_manifest_sha256,"actor_position":world.player.global_position,"actor_condition_level":context.get("actor_condition_level",null),"runtime_condition_identity":context.get("runtime_condition_identity",{}).duplicate(true),"own_portal_fee_adena":int(settings.get("portal_fee_adena",OPTIONS.OWN_MANUAL_PORTAL_FEE_ADENA))}

func walk_to_source_portal(id: int, ticket: Dictionary) -> bool:
	problem=""
	var world: Node=_world()
	if ticket.is_empty() or ticket!=portal_navigation_ticket(id):
		problem="지도·원문 정의·캐릭터 위치가 바뀌었습니다. 포탈 목록을 새로 열어 주세요."; return false
	if _source_travel_busy or int(world.hp)<=0 or world.player.movement_locked or world.player.auto_enabled or world.player.is_stunned() or world.player.is_held() or world.player.is_feared() or not world.charge_skill.is_empty():
		problem="현재 이동 상태에서는 원문 출발점으로 걸어갈 수 없습니다."; return false
	var cell:=Vector2i(int(ticket.portal.SourceX),int(ticket.portal.SourceY))
	if _source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin==cell:
		problem="이미 원문 출발 셀에 있습니다. 자동 포탈 활성은 수행하지 않습니다."; return false
	var target: Vector2=_source_field.coordinates.to_world(Vector2(cell))
	if not _source_field.point_clear(target,4.0):
		problem="원문 출발 셀이 현재 자체 통행에서 차단됩니다."; return false
	var route: PackedVector2Array=world.find_world_path(world.player.global_position,target)
	if route.is_empty() or route[route.size()-1]!=target:
		problem="원문 출발점까지 확인된 보행 경로가 없습니다. 자체 검색 한도: %d셀. 설정에서 한도를 조절할 수 있습니다." % int(settings.get("path_search_limit",8192)); return false
	if ticket!=portal_navigation_ticket(id):
		problem="경로 확인 중 지도·원문 정의·캐릭터 위치가 바뀌었습니다."; return false
	# All checks precede the only movement write. No position/save/fee/portal use.
	world.player.set_manual_click_path(route,target)
	return true

func _use_generic_source_portal(id: int) -> bool:
	problem=""
	var world: Node=_world()
	if _source_travel_busy or not active or not source_owned or _source_portal_provider==null or not is_instance_valid(world):
		problem="검증된 원문 포탈 정의 연결이 없습니다."; return false
	if int(world.hp)<=0 or world.player.movement_locked or world.player.auto_enabled or world.player.is_stunned() or world.player.is_held() or world.player.is_feared() or not world.charge_skill.is_empty() or float(world.portal_cooldown)>0:
		problem="현재 이동 상태에서는 자체 수동 포탈을 사용할 수 없습니다."; return false
	_source_travel_busy=true
	var quote: Dictionary=TRAVEL_PAYMENT.quote(world,int(settings.get("portal_fee_adena",OPTIONS.OWN_MANUAL_PORTAL_FEE_ADENA)))
	if not quote.get("ok",false):problem=str(quote.get("reason","이동 비용 보류"));_source_travel_busy=false;return false
	var result: bool=_prepare_generic_source_travel(id,world,quote.changes)
	_source_travel_busy=false
	return result

func _prepare_generic_source_travel(id: int,world: Node,save_changes: Dictionary={}) -> bool:
	var context: Dictionary=portal_context(id)
	if not context.has("Portal") or not context.Portal is Dictionary or int(context.Portal.get("ID",-1))!=id or not context.has("TargetLand") or not context.TargetLand is Dictionary:
		problem="포탈의 원문 정의를 확인하지 못했습니다."; return false
	var script: Script=load("res://scripts/maps/current523_source_field.gd")
	var proposed: OriginalPlayableField=script.new()
	var options: Dictionary=settings.duplicate(true)
	var target_id: int=int(context.TargetLand.get("ID",-1))
	var catalog: RefCounted=_catalog_for(options)
	if catalog==null: proposed.close(); return false
	if not proposed.configure_verified_catalog(catalog,options.source_manifest_sha256,target_id,{"attribute_rule":str(options.get("attribute_rule","client523_attr_bit0")),"allowed_raw_words":options.allowed_raw_words,"path_search_limit":options.get("path_search_limit",8192),"aden_inferred_placement_enabled":options.get("aden_inferred_placement_enabled",true)}):
		problem="대상 원문 필드 보류: "+str(proposed.problem); proposed.close(); return false
	var territory: Dictionary=context.TargetTerritory
	if (territory.StartX!=territory.EndX or territory.StartY!=territory.EndY) and options.get("portal_landing_policy","EXACT_POINT_ONLY")=="OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1":
		if not _source_portal_provider.has_method("portal_context_for_actor_at_landing") and not _source_portal_provider.has_method("portal_context_for_actor_state_at_landing"):
			problem="면적 도착 셀의 원문 조건을 연결할 정의 제공자가 없습니다.";proposed.close();return false
		var bounds: Array=[territory.StartX,territory.StartY,territory.EndX,territory.EndY]
		var landing: Dictionary=proposed.choose_source_landing(bounds,"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1")
		if not landing.get("ok",false):
			problem="선언 영역 안의 자체 안전 착지 보류: "+str(landing.get("reason","unknown"));proposed.close();return false
		var selected_context: Variant
		if _source_portal_provider.has_method("portal_context_for_actor_state_at_landing"):
			selected_context=_source_portal_provider.call("portal_context_for_actor_state_at_landing",int(settings.native_land_id),str(_source_field.get("source_asset")),id,_actor_state(world),landing.source_cell,"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1")
		else:selected_context=_source_portal_provider.call("portal_context_for_actor_at_landing",int(settings.native_land_id),str(_source_field.get("source_asset")),id,world.get("level"),landing.source_cell,"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1")
		if not selected_context is Dictionary or not _source_context_shape(selected_context):
			problem="선택한 도착 셀의 원문 조건을 읽지 못했습니다.";proposed.close();return false
		for key: String in ["Portal","SourceLand","TargetTerritory","TargetLand"]:
			if selected_context[key]!=context[key]:
				problem="착지 준비 중 원문 포탈 선언이 바뀌었습니다.";proposed.close();return false
		context=_with_map_time_quote(selected_context,_actor_state(world))
	var source_cell: Vector2i=_source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
	var plan: Dictionary=SOURCE_TRAVEL.plan(context,_source_field.get("_raw"),_source_field,proposed,source_cell,str(options.source_manifest_sha256))
	if not plan.get("ok",false):
		problem="자체 수동 이동 보류: "+str(plan.get("reason","unknown")); proposed.close(); return false
	return _commit_source_destination(world,proposed,options,plan.target_position,catalog,context,id,save_changes)

## Content teleport (e.g. 오림의 흔적 Stage.TeleportTerritoryID): the original
## Land and its declared Territory box, first clear walkable cell inside it.
## Same verified catalog/field/renderer path as a portal hop; no fee here.
var _content_entry_land: int=-1
var _content_entry_waive: Array=[]
## Resuming at the character's saved spot in this Land (see resume_saved_spot).
var _resume_land: int=-1
## A character's own saved spot is not an arrival: the in-Land rules that every
## way into a Land already passes (world.gd DUNGEON523_ENTRY_WAIVE,
## ITEM523_SCROLL_ARRIVAL_WAIVE, MAP523_ARRIVAL_WAIVE, WALK_IN_WAIVE and
## CONTENT_ENTRY_WAIVE) do not send it to Giran either. With NoTeleportCome
## alone, closing the game inside a paid 특수 던전, 클라우디아 or 말하는 섬 던전
## 2층 lost the place. InnerCastle (켄트 내성): castle_war.gd puts out who lost
## the castle. SiegeItemDrop and RemoveBuffOnLeave (the siege grounds of 기란 성 and
## 아덴 성): castle_war.gd takes the player home once the siege is over. Still held: BlockLoginEnter (the original login rule,
## e.g. 이계의 균열), MinLevel / MaxLevel, CloseTime and any undeclared rule.
const RESUME_WAIVE: Array[String] = ["NoTeleportCome","NoTeleport","NeverTeleport","CannotEscape","TurnOffAutoForTeleport",
	"NoPurplePushOnDie","NpcBuff","ObjectLazyLoad","LandPlayerSocketTimeoutSecond","IdleTime","UsableCallClan","LandCondition",
	"CompetitionDungeonLand","NoDropItem","NoLoseExperience","NoBookmark","Underground","Underwarter","FlagTerritory",
	"TakeDeathPenaltyFromNPC","NoSpell","NoBuffGroup","NoHellVirtuePoint","KillStreakClassID","AlwaysWakeNpc","WeaponDisable",
	"GivenSpellClassID","NoReusableSoloLand","TheberasBoss","RemoveEarthObjectUserCountOnLeave","PccheckLog","NoHellKillCount","InnerCastle",
	"SiegeItemDrop","SiegeItemDropGrade3","SiegeItemDropGrade4","SiegeItemDropGrade5","SiegeItemDropGrade6","SiegeItemDropGrade7","RemoveBuffOnLeave"]
## Geographic restrictions ignored during normal teleport and return.
const TELEPORT_AREA_WAIVE: Array[String] = ["NoTeleport", "NoTeleportCome", "NeverTeleport", "CannotEscape"]
## Names of the original LandAttribute declarations in force at a position
## of the open 523 field (territory-scoped rows included, Value 0 rows are
## inactive), before any route waive. Empty without an open source field.
func area_declarations(world_position: Vector2) -> Array:
	var names: Array=[]
	for declaration: Dictionary in area_declaration_rows(world_position):
		if not names.has(declaration.name):names.append(declaration.name)
	return names

var _land_rules_key: String = ""
var _land_rules: Dictionary = {}
## Values of a Land-wide LandAttribute rule of the open 523 Land (rows with
## TerritoryID 0, e.g. NoExperience 1, NoBuffGroup BuffGroupID,
## RemoveBuffOnLeave BuffClassID, NoInvokeOption InvokeOptionID), read once
## per Land. Empty without an open source field.
func land_rule_values(name: String) -> Array:
	if not active or not source_owned or _source_field==null or _source_portal_provider==null or not _source_portal_provider.has_method("declarations_at"):return []
	var key: String="%d|%s" % [int(settings.get("native_land_id",-1)),str(_source_field.get("source_asset"))]
	if key!=_land_rules_key:
		_land_rules={}
		# A cell outside every territory: only Land-wide rows apply there.
		for declaration: Dictionary in _source_portal_provider.call("declarations_at",int(settings.native_land_id),str(_source_field.get("source_asset")),Vector2i(-1073741824,-1073741824)):
			if not _land_rules.has(declaration.name):_land_rules[declaration.name]=[]
			_land_rules[declaration.name].append(int(declaration.row.get("Value",0)))
		_land_rules_key=key
	return _land_rules.get(name,[])

## RemoveBuffOnLeave (LandAttribute 174, Value = BuffClassID; 79 rows of the
## party/Orim dungeons): leaving the Land ends those original item buffs.
static func remove_buffs_on_leave(world: Object, buff_class_ids: Array) -> int:
	var removed: int=0
	if buff_class_ids.is_empty():return removed
	for key: Variant in world.active_item_buffs.keys():
		var value: Variant=world.active_item_buffs[key]
		if value is Dictionary and value.get("source_buff_class") is Dictionary and int(value.source_buff_class.get("ID",0)) in buff_class_ids:
			world.active_item_buffs.erase(key);removed+=1
	return removed

## The declarations with their rows (Value/Param1..3), e.g. NoBuffGroup's
## buff group or GivenSpellClassID's spell (current523_source_portal_provider
## .declarations_at).
func area_declaration_rows(world_position: Vector2) -> Array:
	var world: Node=_world()
	if not active or not source_owned or _source_field==null or not is_instance_valid(world) or _source_portal_provider==null or not _source_portal_provider.has_method("declarations_at") or not world_position.is_finite():return []
	var cell: Vector2i=_source_field.world_to_cell(world_position)+_source_field.coordinates.origin
	return _source_portal_provider.call("declarations_at",int(settings.native_land_id),str(_source_field.get("source_asset")),cell)
## Source cell of the start village (Giran, the return destination), for
## resuming a character whose saved spot cannot reopen.
static func village_source_position() -> Array:
	return START_VILLAGE.source_position()

## Set before opening play mode at a character's saved spot (land id, or -1).
func resume_saved_spot(land_id: int) -> void:
	_resume_land=land_id

## In-Land restrictions that do not gate a content teleport into that Land.
const CONTENT_ENTRY_WAIVE := ["NoTeleport","TurnOffAutoForTeleport","NoPurplePushOnDie","NpcBuff","NoTeleportCome"]

## Every move into a Land asks its hours (dungeon_play_service land_refusal).
func _land_time_refusal(land_id: int) -> String:
	var world: Node=_world()
	var service: Variant=world.get("dungeon_play") if is_instance_valid(world) else null
	return service.land_refusal(land_id) if service!=null and service.has_method("land_refusal") else ""

## `save_changes`: prepared save overrides (current523_map_travel_payment)
## saved with the arrival, e.g. a teleport item's debit.
func enter_source_land(land_id: int, bounds: Array, waive: Array = CONTENT_ENTRY_WAIVE, save_changes: Dictionary={}) -> bool:
	if _source_travel_busy: problem="다른 지도 이동을 준비하고 있습니다."; return false
	_last_source_transition={"ok":false,"saved":false,"uncertain":false}
	problem=_land_time_refusal(land_id)
	if not problem.is_empty():return false
	_content_entry_land=land_id;_content_entry_waive=waive.duplicate()
	var moved: bool=_enter_source_land(land_id,bounds,save_changes)
	if moved: _arrived(_world())
	_content_entry_land=-1;_content_entry_waive=[]
	return moved

func _arrived(world: Node) -> void:
	EVENT_PICTURES.arrive(world)
	_boss_hours.call_deferred()

## A Land whose bosses all keep weekly hours says so to who comes outside them;
## one whose bosses are all beaten, when they are back (dungeon_boss_rules523).
const DUNGEON_BOSS=preload("res://scripts/monsters/dungeon_boss_rules523.gd")
func _boss_hours() -> void:
	var world: Node=_world()
	if not active or _source_field==null or not is_instance_valid(world) or world.get("hud")==null: return
	var words: String=SOURCE_SPAWNS.boss_hours(_source_field.data.get("monster_spawn",[]),int(Time.get_unix_time_from_system()))
	if words.is_empty() and is_instance_valid(world.field_population): words=DUNGEON_BOSS.return_words(str(_source_field.data.map_id),_source_field.data.get("monster_spawn",[]),world.field_population.boss_director,Time.get_unix_time_from_system())
	if words.is_empty(): return
	world.hud.show_message(words)
	world.hud.append_log(words)

func enter_source_land_loading(land_id: int, bounds: Array, waive: Array = CONTENT_ENTRY_WAIVE, save_changes: Dictionary={}, prioritize_atlases: bool=false) -> bool:
	if _source_travel_busy: problem="다른 지도 이동을 준비하고 있습니다."; return false
	_last_source_transition={"ok":false,"saved":false,"uncertain":false}
	problem=_land_time_refusal(land_id)
	if not problem.is_empty():return false
	_content_entry_land=land_id;_content_entry_waive=waive.duplicate()
	var moved: bool = await _enter_source_land_impl(land_id,bounds,save_changes,true,prioritize_atlases)
	if moved: _arrived(_world())
	_content_entry_land=-1;_content_entry_waive=[]
	return moved

## --- Walk-in portals (original 523 `Portal`) ------------------------------
## Stepping onto a Portal row's source cell (SourceLandID, SourceX, SourceY)
## moves to its TargetTerritoryID box (Territories LandID/StartX..EndY), like
## the original client's dungeon entrances and stairs. The Portal table has
## no fee column: the walk-in is free. Entry rules of the target Land apply
## with WALK_IN_WAIVE (a portal is the way in, so NoTeleport / NoTeleportCome
## and the non-entry declarations do not hold; MinLevel is still judged). Only a cell change
## into the portal cell fires it: arriving on one (or standing on it while
## the travel cooldown runs) does not, and auto hunting never walks through.
const HALL_DOORS=preload("res://scripts/maps/judgement_hall_doors523.gd")
const PORTAL_DEF=preload("res://scripts/resources/current523_definition_rows.gd")
var _portal_cells_land: int=-2147483647
var _portal_cells: Dictionary={}
var _portal_last_cell: Vector2i=Vector2i(-2147483647,-2147483647)
var last_walk_in_portal: Dictionary={}
## Walk-in entry: CONTENT_ENTRY_WAIVE plus the declarations that do not gate
## an entry (the same non-entry list a teleport item waives, user decision
## 2026-11-15): server/socket/loading/clan-call attributes, LandCondition,
## CompetitionDungeonLand, and the rules that describe play inside the Land,
## which every other way in already passes (world.gd MAP523_ARRIVAL_WAIVE and
## DUNGEON523_ENTRY_WAIVE): the castle dungeons' stairs (NoSpell), 이계의 균열
## (BlockLoginEnter, a login rule) and 에바왕국 61 -> 63 (Underwarter) refused a
## walking player. OkPVPRevengeTeleport (잊혀진 섬) and NoHellKillCount (공허의
## 사원) likewise only name what happens there. TheberasBoss (the three boss
## Lands of 시간의 균열) and RemoveEarthObjectUserCountOnLeave (a count kept when
## leaving 포세이돈 신전) refused every player at 쿠쿨칸의 제단 and 포세이돈 신전,
## whose only way in is an NPC of the Land before them. MinLevel / MaxLevel, CloseTime,
## and every other declaration still hold. PccheckLog (지배의 탑 정상 47223, a
## log of the server) is no entry rule; the six other Lands that name it stay
## held by their own rules (user decision 2026-12-24 "지배는 열어").
const WALK_IN_WAIVE := ["NoTeleport","TurnOffAutoForTeleport","NoPurplePushOnDie","NpcBuff","NoTeleportCome","LandPlayerSocketTimeoutSecond","ObjectLazyLoad","IdleTime","UsableCallClan","LandCondition","CompetitionDungeonLand",
	"NoDropItem","NoLoseExperience","NoBookmark","Underground","Underwarter","FlagTerritory","TakeDeathPenaltyFromNPC","BlockLoginEnter",
	"NoSpell","NoBuffGroup","NoHellVirtuePoint","KillStreakClassID","AlwaysWakeNpc","WeaponDisable","GivenSpellClassID","NoReusableSoloLand",
	"OkPVPRevengeTeleport","NoHellKillCount","TheberasBoss","RemoveEarthObjectUserCountOnLeave","PccheckLog"]
## Cells per trigger tick still counted as walking (2.5x speed cap x 0.2 s ~ 1.2).
const WALK_IN_MAX_STEP: int=4

func source_portal_cells() -> Dictionary:
	var land: int=int(settings.get("native_land_id",-1))
	if land==_portal_cells_land: return _portal_cells
	_portal_cells_land=land
	_portal_cells={}
	if PORTAL_DEF.not_installed() or PORTAL_DEF.row_count("Portal")<=0: return _portal_cells
	for row: Dictionary in PORTAL_DEF.related("Portal","SourceLandID",land):
		if int(row.get("TargetTerritoryID",0))>0: _portal_cells[Vector2i(int(row.SourceX),int(row.SourceY))]=int(row.ID)
	_portal_cells.merge(HALL_DOORS.cells(land))
	return _portal_cells

## Called by the world's field trigger tick. Returns the walk-in result when
## a portal fired, else {}.
func step_source_portal() -> Dictionary:
	return call("_step_source_portal_impl",false)

func step_source_portal_loading() -> Dictionary:
	return await _step_source_portal_impl(true)

func _step_source_portal_impl(loading: bool) -> Dictionary:
	var world: Node=_world()
	if not active or not source_owned or _source_field==null or not is_instance_valid(world) or str(settings.get("navigation_profile",""))!=OPTIONS.GENERIC: return {}
	var land_changed: bool=int(settings.get("native_land_id",-1))!=_portal_cells_land
	var cells: Dictionary=source_portal_cells()
	var cell: Vector2i=_source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
	if cell==_portal_last_cell: return {}
	var was: Vector2i=_portal_last_cell
	_portal_last_cell=cell
	# A new Land or a jump of more than a few cells (teleport, respawn) is an
	# arrival, not a walk: nothing fires.
	if land_changed or was==Vector2i(-2147483647,-2147483647) or maxi(absi(cell.x-was.x),absi(cell.y-was.y))>WALK_IN_MAX_STEP: return {}
	if _source_travel_busy or float(world.portal_cooldown)>0.0 or world.player.auto_enabled or int(world.hp)<=0 or world.player.movement_locked: return {}
	# The trigger tick runs every 0.2 s: check every cell walked since the last one.
	var steps: int=maxi(absi(cell.x-was.x),absi(cell.y-was.y))
	for step: int in range(1,steps+1):
		var passed: Vector2i=Vector2i(roundi(lerpf(was.x,cell.x,float(step)/steps)),roundi(lerpf(was.y,cell.y,float(step)/steps)))
		if cells.has(passed):
			if loading:
				return await preload("res://scripts/boot/dungeon_loading.gd").run(world,Callable(self,"_use_walk_in_portal_impl").bind(int(cells[passed]),true))
			return use_walk_in_portal(int(cells[passed]))
	return {}

func use_walk_in_portal(id: int) -> Dictionary:
	return call("_use_walk_in_portal_impl",id,false)

func _use_walk_in_portal_impl(id: int, loading: bool) -> Dictionary:
	var world: Node=_world()
	var portal: Dictionary=PORTAL_DEF.row("Portal",id) if id>0 else {}
	var territory: Dictionary=PORTAL_DEF.row("Territories",int(portal.get("TargetTerritoryID",0))) if not portal.is_empty() else HALL_DOORS.arrival(id)
	if territory.is_empty():
		last_walk_in_portal={"ok":false,"id":id,"reason":"포탈 도착 지역(Territories) 원본 행이 없습니다"}
		return last_walk_in_portal
	var bounds: Array=[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)]
	var moved: bool
	if loading: moved=await enter_source_land_loading(int(territory.LandID),bounds,WALK_IN_WAIVE)
	else: moved=enter_source_land(int(territory.LandID),bounds,WALK_IN_WAIVE)
	world.portal_cooldown=2.0
	if moved:
		world.player.clear_click_path(); world.player.velocity=Vector2.ZERO; world.player.set_touch_vector(Vector2.ZERO)
		# The arrival cell never fires a portal by itself.
		_portal_cells_land=-2147483647
		_portal_last_cell=_source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
	last_walk_in_portal={"ok":moved,"id":id,"land_id":int(territory.LandID),"bounds":bounds,"reason":"" if moved else problem}
	return last_walk_in_portal

## Why the declared rules of `land_id` would refuse an arrival into `bounds`
## now ("" when they would not), in the form a refused move leaves in
## `problem`. For a question asked before the move, which judges again.
func entry_refusal(land_id: int, bounds: Array, waive: Array) -> String:
	var world: Node=_world()
	if not active or not source_owned or not is_instance_valid(world) or not valid_landing_bounds(bounds): return ""
	var spent: String=_land_time_refusal(land_id)
	if not spent.is_empty(): return spent
	var cell:=Vector2i((int(bounds[0])+int(bounds[2]))/2,(int(bounds[1])+int(bounds[3]))/2)
	var entry: Dictionary=_entry_context(land_id,str(PORTAL_DEF.row("Land",land_id).get("AssetPath","")),cell,_actor_state(world),"",waive)
	var hold: String=str(entry.get("source_travel_hold",""))
	if hold.is_empty(): return ""
	var before: String=problem
	problem=hold
	_explain_arrival_hold(entry)
	var refusal: String=problem
	problem=before
	return refusal

## Availability of the Land as a whole, for callers without an arrival box.
func source_land_ready(land_id: int) -> String:
	return source_lands_ready([land_id])[land_id]

func source_lands_ready(land_ids: Array[int]) -> Dictionary:
	var destinations: Array[Dictionary] = []
	for land_id: int in land_ids: destinations.append({"land":land_id})
	var reasons: Array[String] = source_landing_readiness(destinations)
	var results: Dictionary = {}
	for i: int in land_ids.size(): results[land_ids[i]] = reasons[i]
	return results

## Check exact original arrival boxes for the visible destinations. Reuse the
## catalog already verified for this session; the travel owner re-verifies it.
func source_landing_readiness(destinations: Array[Dictionary]) -> Array[String]:
	var results: Array[String] = []
	if destinations.is_empty(): return results
	var catalog: RefCounted
	var unavailable: String = "원본 지도에서만 입장할 수 있습니다."
	if active and source_owned and is_instance_valid(_world()) and settings.get("navigation_profile") == OPTIONS.GENERIC:
		unavailable = "지도 자료를 읽을 수 없어 입장할 수 없습니다."
		if _cached_catalog != null and _cached_catalog.catalog_directory() == settings.raw_root \
				and _cached_catalog.catalog_identity().get("manifest_sha256") == settings.source_manifest_sha256:
			catalog = _cached_catalog
		else:
			catalog = _catalog_for(settings)
	var checked: Dictionary = {}
	for destination: Dictionary in destinations:
		if catalog == null:
			results.append(unavailable)
			continue
		var area := Rect2i()
		if destination.has("bounds"):
			var bounds: Variant = destination.bounds
			if not bounds is Array or not valid_landing_bounds(bounds):
				results.append("원본 도착 범위를 확인할 수 없습니다.")
				continue
			var first := Vector2i(int(bounds[0]), int(bounds[1]))
			var last := Vector2i(int(bounds[2]), int(bounds[3]))
			area = Rect2i(first, last - first + Vector2i.ONE)
		results.append(_land_ready_reason(catalog, int(destination.get("land", -1)), area, checked))
	return results

func _land_ready_reason(catalog: RefCounted, land_id: int, area: Rect2i, checked: Dictionary) -> String:
	var land: Dictionary=catalog.call("land_record",land_id)
	if land.is_empty(): return "설치된 리소스 팩에 이 던전 지도가 없어 입장할 수 없습니다."
	if land.policy_status!="classified" or not land.excluded_content.is_empty():
		return "현재 이동 대상에서 제외된 지역입니다."
	var declaration: Variant=land.get("declaration",{})
	var asset_path: String=str(declaration.get("AssetPath","")) if declaration is Dictionary else ""
	var asset: Dictionary=catalog.call("asset_record",asset_path) if not asset_path.is_empty() else {}
	if asset.is_empty() or str(asset.get("status",""))!="ready" or int(asset.get("ready_count",0))<=0:
		return "설치된 리소스 팩에 이 던전 지도가 없어 입장할 수 없습니다."
	var key: Array = [asset_path, area]
	if not checked.has(key):
		checked[key] = LANDING_AVAILABILITY.has_installed_s32(catalog, asset_path, area, bool(settings.get("aden_inferred_placement_enabled", true)))
	if not checked[key]:
		return "목적지의 원본 지도 조각이 설치되지 않았습니다." if area.has_area() else "설치된 리소스 팩에 이 던전 지도가 없어 입장할 수 없습니다."
	return ""

## Result of the last save-carrying transition: {"ok","saved","uncertain"}.
func last_source_transition() -> Dictionary:
	return _last_source_transition.duplicate(true)

## A landing box is [StartX, StartY, EndX, EndY] in whole source cells. An
## empty/short/non-integer box used to be indexed before validation: the script
## error left _source_travel_busy set, so every later map move was refused.
static func valid_landing_bounds(bounds: Array) -> bool:
	if bounds.size()!=4: return false
	for value: Variant in bounds:
		if not GENERIC_CATALOG.S32_FORMAT._uint(value, 65535): return false
	return int(bounds[0])<=int(bounds[2]) and int(bounds[1])<=int(bounds[3])

## A destination area larger than one landing search (공허의 사원 순간 이동
## 주문서: the whole Land, "임의의 장소로 순간 이동"): clear cells of random small
## boxes inside it, within the same cell budget.
const RANDOM_LANDING_TRIES: int=64
const RANDOM_LANDING_BOX: int=8
func _random_landing(field: OriginalPlayableField, bounds: Array, refused: Dictionary) -> Dictionary:
	var generator:=RandomNumberGenerator.new()
	generator.randomize()
	for attempt: int in RANDOM_LANDING_TRIES:
		var x: int=generator.randi_range(int(bounds[0]),int(bounds[2]))
		var y: int=generator.randi_range(int(bounds[1]),int(bounds[3]))
		var landing: Dictionary=field.choose_source_landing([x,y,mini(int(bounds[2]),x+RANDOM_LANDING_BOX-1),mini(int(bounds[3]),y+RANDOM_LANDING_BOX-1)],"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1",RANDOM_LANDING_BOX*RANDOM_LANDING_BOX)
		if landing.get("ok",false):return landing
	return refused

func _enter_source_land(land_id: int, bounds: Array, save_changes: Dictionary={}) -> bool:
	# This branch never yields. Keep existing synchronous consumers/fixtures.
	return call("_enter_source_land_impl",land_id,bounds,save_changes,false)

## {} except for the few arrival boxes that cover several closed rooms.
const SCATTERED_LANDING=preload("res://scripts/maps/scattered_landing523.gd")
func _scattered_landing(proposed: OriginalPlayableField, land_id: int, bounds: Array) -> Dictionary:
	if SCATTERED_LANDING.box_for(land_id,bounds).is_empty():return {}
	var random:=RandomNumberGenerator.new()
	random.randomize()
	return SCATTERED_LANDING.choose(proposed,land_id,bounds,random)

func _enter_source_land_impl(land_id: int, bounds: Array, save_changes: Dictionary, loading: bool, prioritize_atlases: bool=false) -> bool:
	problem=""
	if not valid_landing_bounds(bounds):
		problem="도착 범위 오류: "+str(bounds); return false
	var world: Node=_world()
	if _source_travel_busy or not active or not source_owned or not is_instance_valid(world) or str(settings.get("navigation_profile",""))!=OPTIONS.GENERIC:
		problem="원문 지도 이동을 사용할 수 없습니다(523 원문 필드 아님)."; return false
	_source_travel_busy=true
	var completed: bool=false
	var catalog: RefCounted=_catalog_for(settings)
	if catalog!=null:
		var script: Script=load("res://scripts/maps/current523_source_field.gd")
		var proposed: OriginalPlayableField=script.new()
		var mark: int=FRAME_HITCH.now()
		var verified: bool=proposed.configure_verified_catalog(catalog,settings.source_manifest_sha256,land_id,{"attribute_rule":str(settings.get("attribute_rule","client523_attr_bit0")),"allowed_raw_words":settings.allowed_raw_words,"path_search_limit":settings.get("path_search_limit",8192),"aden_inferred_placement_enabled":settings.get("aden_inferred_placement_enabled",true)})
		mark=FRAME_HITCH.detail_next("land.field_verify",mark)
		if verified:
			var landing: Dictionary=_scattered_landing(proposed,land_id,bounds)
			if landing.is_empty():landing=proposed.choose_source_landing(bounds,"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1" if bounds[0]!=bounds[2] or bounds[1]!=bounds[3] else "EXACT_POINT_ONLY")
			if landing.get("reason","")=="search_budget_exhausted":landing=_random_landing(proposed,bounds,landing)
			FRAME_HITCH.detail("land.choose_landing",mark)
			if landing.get("ok",false):
				if loading:
					var candidate: Node = await _prepare_arrival(world,proposed,settings,landing.source_cell,catalog,prioritize_atlases)
					if is_instance_valid(candidate): completed=_commit_source_destination(world,proposed,settings.duplicate(true),landing.source_cell,catalog,{},-1,save_changes,candidate)
					else: proposed.close()
				else: completed=_commit_source_destination(world,proposed,settings.duplicate(true),landing.source_cell,catalog,{},-1,save_changes)
			else:problem="도착 셀 없음: "+str(landing.get("reason",""));proposed.close()
		else:problem="원문 필드 보류: "+str(proposed.get("problem"));proposed.close()
	_source_travel_busy=false
	return completed

## World position of an absolute source cell on the active original Land.
func source_cell_point(cell: Vector2i) -> Vector2:
	if not active or not source_owned or _source_field==null: return Vector2.INF
	return _source_field.coordinates.to_world(Vector2(cell))

func current_source_land() -> Dictionary:
	if not active or not source_owned or _source_field==null: return {}
	var cell: Vector2i=_source_field.world_to_cell(_world().player.global_position)+_source_field.coordinates.origin
	return {"land_id":int(settings.get("native_land_id",-1)),"cell":[cell.x,cell.y]}

const RETURN_DESTINATION = preload("res://scripts/maps/current523_return_destination.gd")

func _village_return_point(field: OriginalPlayableField, radius: int, destination: Dictionary = {}) -> Dictionary:
	var route: Dictionary = RETURN_DESTINATION.start_village() if destination.is_empty() else destination
	var center := Vector2i(route.location.X,route.location.Y)
	var village: Rect2i = route.village
	for ring: int in range(radius+1):
		for y: int in range(center.y-ring,center.y+ring+1):
			for x: int in range(center.x-ring,center.x+ring+1):
				if maxi(absi(x-center.x),absi(y-center.y))!=ring:continue
				var cell:=Vector2i(x,y)
				if not village.has_point(cell): continue
				var info: Dictionary=field.call("source_cell_info",cell)
				if info.get("status")!="allowed" or info.get("walkable")!=true:continue
				var position: Vector2=field.coordinates.to_world(Vector2(cell))
				if field.point_clear(position,4.0):return {"ok":true,"source_cell":cell,"position":position,"ring":ring}
	return {"ok":false,"reason":"%s에 안전하게 귀환할 위치가 없습니다." % str(route.name)}

## Special dungeon exits may waive their own in-Land rules in addition to
## the geographic teleport rules shared by normal returns.
func return_to_aden(save_changes: Dictionary={}, departure_waive: Array=[], item_id: int=0) -> Dictionary:
	return call("_return_to_aden_impl",save_changes,departure_waive,false,item_id)

func return_to_aden_loading(save_changes: Dictionary, departure_waive: Array, item_id: int=0) -> Dictionary:
	return await _return_to_aden_impl(save_changes,departure_waive,true,item_id)

## Restart after death (death/runtime.resurrect): the original restarts at the
## restart village of the Land (Locations "[리스타트 좌표]" rows with their
## TerritoriesVillage, the same Land→village rule as a return scroll:
## current523_return_destination.for_scroll), not at the cell where the player
## entered this Land. A dead player has no movement state and no departure
## rule holds a restart. The caller saves the revive itself afterwards.
func restart_after_death() -> Dictionary:
	return call("_return_to_aden_impl",{},[],false,0,true)

## The movement state that refuses a return right now ("" = none): the same
## states _return_to_aden_impl refuses with "현재 이동 상태에서는 귀환할 수
## 없습니다.". All are transient (death aside): portal_cooldown is the 2 s
## travel cooldown set on every map arrival. Callers that retry (the schedule
## return route) wait on this; they never bypass it.
func return_movement_block(world: Node = null) -> String:
	if world == null: world = _world()
	if not is_instance_valid(world): return "world"
	if int(world.hp)<=0: return "dead"
	if world.player.movement_locked: return "movement_locked"
	if world.player.is_stunned(): return "stunned"
	if world.player.is_held(): return "held"
	if world.player.is_feared(): return "feared"
	if not world.charge_skill.is_empty(): return "charge_skill"
	if float(world.portal_cooldown)>0: return "portal_cooldown"
	return ""

func _return_to_aden_impl(save_changes: Dictionary, departure_waive: Array, loading: bool, item_id: int, restart: bool=false) -> Dictionary:
	problem="";_last_source_transition={"ok":false,"saved":false,"uncertain":false}
	var world: Node=_world()
	if _source_travel_busy or not active or not source_owned or not is_instance_valid(world):
		return {"ok":false,"saved":false,"reason":"현재 원문 맵의 귀환 소비자가 없습니다."}
	var permitted: Dictionary=TRAVEL_PAYMENT.quote(world,0) if not restart else {"ok":true}
	if not permitted.get("ok",false):return permitted
	# Auto hunting does not block a return (user request 2026-12-08 "자동 사냥
	# 중에도 귀환 가능"): the return button and every return scroll work while
	# it runs, and it is turned off on arrival in the village, like the 523 map
	# teleport (current523_map_teleport turns auto hunting off on arrival).
	if not restart and (int(world.hp)<=0 or world.player.movement_locked or world.player.is_stunned() or world.player.is_held() or world.player.is_feared() or not world.charge_skill.is_empty() or float(world.portal_cooldown)>0):
		return {"ok":false,"saved":false,"reason":"현재 이동 상태에서는 귀환할 수 없습니다.","movement_block":return_movement_block(world)}
	var destination: Dictionary = RETURN_DESTINATION.start_village()
	_source_travel_busy=true
	var completed: bool=false
	if settings.navigation_profile==OPTIONS.GENERIC:
		var current_cell: Vector2i=_source_field.world_to_cell(world.player.global_position)+_source_field.coordinates.origin
		var departure: Dictionary=_entry_context(int(settings.native_land_id),str(_source_field.get("source_asset")),current_cell,_actor_state(world))
		var allowed_departure: Array=TELEPORT_AREA_WAIVE + departure_waive
		if departure.get("source_travel_holds") is Array:
			var kept: Array=[]
			for hold: Variant in departure.source_travel_holds:
				if not (hold is Dictionary and hold.get("reason")=="native_attribute_requires_policy" and str(hold.get("type",{}).get("Name","")) in allowed_departure):kept.append(hold)
			if kept.is_empty():departure.source_travel_hold=""
		if not restart and not str(departure.get("source_travel_hold","missing")).is_empty():
			problem="현재 원문 지역의 이동 제한으로 귀환을 보류합니다."
			_source_travel_busy=false
			return {"ok":false,"saved":false,"handled":true,"reason":problem}
		if item_id > 0 or restart:
			destination = RETURN_DESTINATION.for_scroll(item_id,int(settings.native_land_id),current_cell)
			if destination.is_empty():
				_source_travel_busy = false
				return {"ok":false,"saved":false,"handled":true,"reason":"이 주문서의 귀환 위치를 확인할 수 없습니다."}
		completed = await _arrive_at_return(world,destination,save_changes,loading)
		# A home village this build cannot open must not hold a dead player or a
		# scroll: 기란 마을 is the return where the original gives none.
		if not completed and not _last_source_transition.get("uncertain",false) and not _last_source_transition.has("reason") and int(destination.location.ID) != int(START_VILLAGE.LOCATION.ID):
			var held: String = problem
			destination = RETURN_DESTINATION.start_village()
			completed = await _arrive_at_return(world,destination,save_changes,loading)
			if completed: print("CURRENT523_RETURN_FALLBACK ",held.left(200))
	elif loading:
		var landing: Dictionary = _village_return_point(_source_field,int(settings.get("aden_return_radius",8)))
		if not landing.get("ok",false): problem=str(landing.reason)
		elif await prepare_same_land(landing.position): completed=_return_within_aden(world,save_changes)
	else: completed=_return_within_aden(world,save_changes)
	_source_travel_busy=false
	if completed and not restart: EVENT_PICTURES.arrive(world)
	var auto_off: bool = completed and world.player.auto_enabled
	if auto_off: world.player.set_auto_enabled(false)
	var result: Dictionary=_last_source_transition.duplicate(true)
	result["auto_turned_off"]=auto_off
	result.merge({"ok":completed,"handled":true,"policy":destination.policy,
		"source_location":destination.location.duplicate(true),"native_return_relation_verified":false,
		"reason":"%s로 귀환했습니다." % str(destination.name) if completed else problem},true)
	return result

## Opens the destination Land and lands in its village. Synchronous unless
## `loading`.
func _arrive_at_return(world: Node, destination: Dictionary, save_changes: Dictionary, loading: bool) -> bool:
	var arrival_waive: Array = TELEPORT_AREA_WAIVE + START_VILLAGE.ENTRY_WAIVE + destination.get("entry_waive",[])
	# A dungeon's home village lies on a dungeon Land: only the rules that
	# describe play inside it are waived, as for its walk-in portal, and the
	# server's cap on players in a region.
	if destination.get("in_land_rules",false): arrival_waive += WALK_IN_WAIVE + ["MaxPlayerCountByRegion"]
	var catalog: RefCounted=_catalog_for(settings)
	if catalog==null: return false
	var script: Script=load("res://scripts/maps/current523_source_field.gd")
	var proposed: OriginalPlayableField=script.new()
	if not proposed.configure_verified_catalog(catalog,settings.source_manifest_sha256,int(destination.location.LandID),{"attribute_rule":str(settings.get("attribute_rule","client523_attr_bit0")),"allowed_raw_words":settings.allowed_raw_words,"path_search_limit":settings.get("path_search_limit",8192),"aden_inferred_placement_enabled":settings.get("aden_inferred_placement_enabled",true)}):
		problem="귀환할 마을의 지도 자료를 불러올 수 없습니다.";proposed.close()
		return false
	var landing: Dictionary=_village_return_point(proposed,int(settings.get("aden_return_radius",8)),destination)
	if not landing.get("ok",false):
		problem=str(landing.reason);proposed.close()
		return false
	if not loading: return _commit_source_destination(world,proposed,settings.duplicate(true),landing.source_cell,catalog,{},-1,save_changes,null,arrival_waive)
	var candidate: Node = await _prepare_arrival(world,proposed,settings,landing.source_cell,catalog,false,arrival_waive)
	if not is_instance_valid(candidate):
		proposed.close()
		return false
	return _commit_source_destination(world,proposed,settings.duplicate(true),landing.source_cell,catalog,{},-1,save_changes,candidate,arrival_waive)

func _return_within_aden(world: Node,save_changes: Dictionary) -> bool:
	var landing: Dictionary=_village_return_point(_source_field,int(settings.get("aden_return_radius",8)))
	if not landing.get("ok",false):problem=str(landing.reason);return false
	var old_position: Vector2=world.player.global_position
	var previous_options: Dictionary=OPTIONS.read()
	world.player.global_position=landing.position
	world.player.camera.reset_smoothing();world.player.camera.force_update_scroll()
	_renderer.refresh_visible()
	if not str(_renderer.get("problem")).is_empty():
		world.player.global_position=old_position;world.player.camera.reset_smoothing();world.player.camera.force_update_scroll()
		problem="아덴 귀환 화면을 준비하지 못했습니다.";return false
	var checkpoint: Dictionary=_source_checkpoint()
	if OPTIONS.write(checkpoint)!=OK:
		world.player.global_position=old_position;world.player.camera.reset_smoothing();world.player.camera.force_update_scroll()
		_renderer.refresh_visible();problem="아덴 귀환 위치를 저장하지 못했습니다.";return false
	var payment: Dictionary={"ok":true,"saved":false,"uncertain":false}
	if not save_changes.is_empty():payment=TRAVEL_PAYMENT.commit(world,save_changes)
	_last_source_transition=payment.duplicate(true)
	if not payment.get("ok",false) and not payment.get("uncertain",false):
		world.player.global_position=old_position;world.player.camera.reset_smoothing();world.player.camera.force_update_scroll()
		_renderer.refresh_visible()
		if OPTIONS.write(previous_options)!=OK:_renderer_problem("귀환 저장 실패 후 위치 복원이 미확정이라 안전 복귀합니다.",_renderer)
		problem=str(payment.get("reason","귀환 저장 실패"));return false
	settings=checkpoint
	world.player.clear_click_path();world.player.set_touch_vector(Vector2.ZERO);world.player.velocity=Vector2.ZERO
	if is_instance_valid(world.world_interactions):world.world_interactions.cancel_gesture()
	world.portal_cooldown=2.0
	if payment.get("uncertain",false):problem=str(payment.reason);return false
	if save_changes.has("gold"):world.set("gold",int(save_changes.gold))
	return true

func same_land_prepared(destination: Vector2) -> bool:
	var world: Node = _world()
	if not active or not is_instance_valid(world) or not is_instance_valid(_renderer): return false
	return _renderer.actor_point_ok(destination) and _renderer.is_ground_ready(_renderer.destination_view(destination,world.player.camera))


## For point travel under the loading cover. Prepare ground without publishing
## a provisional player location, collision change or save.
func prepare_same_land(destination: Vector2) -> bool:
	var world: Node = _world()
	var renderer: Node = _renderer
	if not active or not is_instance_valid(world) or not is_instance_valid(renderer):
		problem = "현재 원문 화면을 사용할 수 없습니다."
		return false
	if not renderer.actor_point_ok(destination):
		problem = "도착 위치를 확인할 수 없습니다."
		return false
	var loader = preload("res://scripts/boot/dungeon_loading.gd")
	var screen: Rect2 = renderer.destination_view(destination,world.player.camera)
	if not renderer.is_ground_ready(screen):
		loader.report(world,"도착 지역의 바닥을 준비하는 중")
		renderer.begin_arrival_view(screen)
		var ready: bool = await _wait_arrival(world,renderer)
		if is_instance_valid(renderer) and renderer.is_inside_tree(): renderer.end_arrival_view()
		if not ready: return false
	loader.arrival_ready(world)
	return true


var arrival_timeout_msec: int = 60000

## Chunks around the arrival (2 chunks around the landing chunk) whose
## navigation rows are made while the loading cover is still up, a few per
## frame within ARRIVAL_NAVIGATION_FRAME_BUDGET_USEC. The renderer's worker has usually already
## run the small-obstacle rule on them (its mailbox result is taken here);
## otherwise the main-thread fallback runs now, behind the cover, instead of on
## the first moves after arrival. Same _source_chunk path, so the same grid.
const ARRIVAL_NAVIGATION_RADIUS_CHUNKS: int = 2
const ARRIVAL_NAVIGATION_FRAME_BUDGET_USEC: int = 8000
var last_arrival_navigation: Dictionary = {}

func _prepare_arrival_navigation(world: Node, proposed: OriginalPlayableField, destination: Vector2i) -> bool:
	last_arrival_navigation = {}
	if not proposed.has_method("navigation_chunk_origins_near"): return true
	var tree: SceneTree = world.get_tree()
	var origins: Array = proposed.call("navigation_chunk_origins_near",destination,ARRIVAL_NAVIGATION_RADIUS_CHUNKS)
	var started: int = Time.get_ticks_usec()
	var held: int = 0
	var frame_started: int = Time.get_ticks_usec()
	var frames: int = 0
	for origin: Vector2i in origins:
		if bool(proposed.call("prepare_navigation_chunk",origin)): held += 1
		# Several chunks per loading frame, up to a small budget.
		if Time.get_ticks_usec() - frame_started < ARRIVAL_NAVIGATION_FRAME_BUDGET_USEC: continue
		await tree.process_frame
		frames += 1
		frame_started = Time.get_ticks_usec()
		if not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion():
			problem = "도착 화면 준비가 취소되었습니다."
			return false
	last_arrival_navigation = {"chunks":origins.size(),"held":held,"usec":Time.get_ticks_usec()-started,"frames":frames,
		"metrics":(proposed.get("small_obstacle_metrics") as Dictionary).duplicate() if proposed.get("small_obstacle_metrics") is Dictionary else {}}
	return true

## No save/fee/map ownership change until visible ground has actually rendered.
## Only the loading UI opts into yielding; synchronous fixtures/API stay intact.
func _prepare_arrival(world: Node, proposed: OriginalPlayableField, options: Dictionary, destination: Vector2i, catalog: RefCounted, prioritize_atlases: bool=false, arrival_waive: Array=[]) -> Node:
	var loader = preload("res://scripts/boot/dungeon_loading.gd")
	# Check the chosen cell before allocating destination render targets. The
	# commit still evaluates the rules and time at the end of preparation.
	var entry: Dictionary = _entry_context(int(proposed.get("native_land").ID),str(proposed.get("source_asset")),destination,_actor_state(world),"",arrival_waive)
	var hold: String = str(entry.get("source_travel_hold","map_entry_definition_missing"))
	if not hold.is_empty():
		problem = "원문 지역 조건 보류: " + hold
		_explain_arrival_hold(entry)
		return null
	loader.report(world,"도착 지역의 바닥을 준비하는 중")
	var tiles: RefCounted = _tiles_for(options)
	if tiles == null: return null
	var tree: SceneTree = world.get_tree()
	if tree.paused and is_instance_valid(_renderer) and _renderer is RENDERER:
		_renderer.trim_departure_cache()
	# Let queued buffers go before starting the destination uploads. The
	# source's visible blocks and its gameplay state still belong to it. The
	# field check and this configure also land in separate loading frames
	# (phone 523.1290: 1.1-1.6 s + 0.9-1.4 s in one frame).
	await tree.process_frame
	if not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion():
		problem = "도착 화면 준비가 취소되었습니다."
		return null
	var player: Node2D = world.player
	var position: Vector2 = player.global_position
	var camera: Camera2D = player.camera
	var limits: Array = [camera.limit_left,camera.limit_top,camera.limit_right,camera.limit_bottom]
	player.global_position=proposed.coordinates.to_world(Vector2(destination))
	camera.limit_left=floori(proposed.bounds.position.x); camera.limit_top=floori(proposed.bounds.position.y)
	camera.limit_right=ceili(proposed.bounds.end.x); camera.limit_bottom=ceili(proposed.bounds.end.y)
	camera.reset_smoothing(); camera.force_update_scroll()
	var candidate = RENDERER.new()
	candidate.prioritize_arrival_atlases = prioritize_atlases
	candidate.process_mode=Node.PROCESS_MODE_DISABLED
	candidate.hide()
	world.add_child(candidate)
	var configure_started: int = FRAME_HITCH.now()
	var valid: bool = candidate.try_configure(proposed,player,options.raw_root,options.tile_root,Vector2(options.offset_x,options.offset_y),str(options.tile_manifest_sha256),catalog,tiles,true)
	FRAME_HITCH.detail("land.arrival_configure", configure_started)
	# Configuration still validates the real destination projection. Restore
	# the source actor before yielding; the candidate streams that saved view.
	if is_instance_valid(player): player.global_position=position
	if is_instance_valid(camera):
		camera.limit_left=limits[0]; camera.limit_top=limits[1]; camera.limit_right=limits[2]; camera.limit_bottom=limits[3]
		camera.reset_smoothing(); camera.force_update_scroll()
	if valid:
		# The opaque loading cover has already painted. Skip submitting the
		# departing terrain behind it; keep its scene and collision for rollback.
		var cover: Node = tree.get_first_node_in_group(loader.GROUP)
		var departure: Node2D = _renderer
		var hide_departure: bool = cover != null and cover.visible and cover.painted \
			and is_instance_valid(departure) and departure.visible
		if hide_departure: departure.hide()
		valid = await _wait_arrival(world,candidate)
		if valid: valid = await _prepare_arrival_navigation(world,proposed,destination)
		if hide_departure and is_instance_valid(departure) and not departure.is_queued_for_deletion(): departure.show()
	else:
		problem = "도착 화면 확인 실패: " + str(candidate.arrival_readiness().get("reason",""))
	if not valid:
		if problem.is_empty(): problem="도착 화면 확인 실패"
		if is_instance_valid(candidate): candidate.queue_free()
		return null
	loader.arrival_ready(world)
	loader.report(world,"통행과 캐릭터 배치를 확인하고 입장을 확정하는 중")
	return candidate

## Wait only on bounded renderer work. All fallible preparation precedes payment.
## With the tree paused for travel nothing else plays in these frames: the
## tile pack may upload its decoded atlases in a burst (tile_pack arrival_burst).
func _wait_arrival(world: Node, candidate: Node) -> bool:
	var tiles: Variant = candidate.get("_tile_pack")
	var burst: bool = tiles is Object and "arrival_burst" in tiles and world.get_tree().paused
	if burst: tiles.arrival_burst = true
	var ready: bool = await _wait_arrival_frames(world, candidate)
	if burst and is_instance_valid(tiles): tiles.arrival_burst = false
	return ready

func _wait_arrival_frames(world: Node, candidate: Node) -> bool:
	var tree: SceneTree = world.get_tree()
	var started: int = Time.get_ticks_msec()
	while is_instance_valid(world) and world.is_inside_tree() and not world.is_queued_for_deletion() and is_instance_valid(candidate):
		var readiness: Dictionary = candidate.arrival_readiness()
		if readiness.get("failed",false): problem=str(readiness.get("reason","도착 화면 준비 실패")); return false
		if readiness.get("ready",false): return true
		if Time.get_ticks_msec()-started >= arrival_timeout_msec:
			problem="도착 화면 준비 시간이 초과되었습니다. 현재 지역과 비용을 보존했습니다."
			return false
		await tree.process_frame
		if is_instance_valid(world) and world.is_inside_tree() and not world.is_queued_for_deletion() and is_instance_valid(candidate): candidate._process_step(0.0)
	problem="도착 화면 준비가 취소되었습니다."
	return false

func _explain_arrival_hold(entry: Dictionary) -> void:
	if not problem.ends_with("native_definition_conditions_require_policy"): return
	var holds: Array[String] = []
	for hold: Variant in entry.get("source_travel_holds",[]):
		holds.append(str(hold.get("reason",""))+":"+str(hold.get("type",{}).get("Name","")) if hold is Dictionary else str(hold))
	if not holds.is_empty(): problem += " " + ", ".join(holds)

func _commit_source_destination(world: Node,proposed: OriginalPlayableField,options: Dictionary,destination: Vector2i,catalog: RefCounted,context: Dictionary={},id: int=-1,save_changes: Dictionary={},prepared_candidate: Node=null,arrival_waive: Array=[]) -> bool:
	_last_source_transition={"ok":false,"saved":false,"uncertain":false}
	var mark: int=FRAME_HITCH.now()
	var target_id: int=int(proposed.get("native_land").ID)
	var position: Vector2=proposed.coordinates.to_world(Vector2(destination))
	proposed.data.spawn_position=[position.x,position.y]
	var tiles: RefCounted=_tiles_for(options)
	if tiles==null: proposed.close(); return false
	var previous_position: Vector2=world.player.global_position
	var camera: Camera2D=world.player.camera
	var previous_camera: Dictionary={"left":camera.limit_left,"top":camera.limit_top,"right":camera.limit_right,"bottom":camera.limit_bottom}
	world.player.global_position=position
	camera.limit_left=floori(proposed.bounds.position.x); camera.limit_top=floori(proposed.bounds.position.y)
	camera.limit_right=ceili(proposed.bounds.end.x); camera.limit_bottom=ceili(proposed.bounds.end.y)
	camera.reset_smoothing(); camera.force_update_scroll()
	var candidate: Node = prepared_candidate
	if candidate == null:
		candidate=RENDERER.new()
		candidate.name="Current523GenericTravelRenderer"
		candidate.process_mode=Node.PROCESS_MODE_DISABLED; candidate.hide(); world.add_child(candidate)
		var valid: bool=candidate.try_configure(proposed,world.player,options.raw_root,options.tile_root,Vector2(options.offset_x,options.offset_y),str(options.tile_manifest_sha256),catalog,tiles)
		world.player.global_position=previous_position
		camera.limit_left=previous_camera.left; camera.limit_top=previous_camera.top; camera.limit_right=previous_camera.right; camera.limit_bottom=previous_camera.bottom
		camera.reset_smoothing(); camera.force_update_scroll()
		if not valid:
			problem="도착 화면 확인 실패: "+str(candidate.problem); candidate.queue_free(); proposed.close(); return false
	else:
		# Prepared while the world was paused; no repeat cold configure here.
		world.player.global_position=previous_position
		camera.limit_left=previous_camera.left; camera.limit_top=previous_camera.top; camera.limit_right=previous_camera.right; camera.limit_bottom=previous_camera.bottom
		camera.reset_smoothing(); camera.force_update_scroll()
	mark=FRAME_HITCH.detail_next("land.commit_renderer",mark)
	var actor_state: Dictionary=_actor_state(world)
	# Rendering may take wall time. Consume the current source AND target
	# conditions again before committing a transition across a date boundary.
	if id>=0:
		var final_context: Variant
		if _source_portal_provider.has_method("portal_context_for_actor_state_at_landing"):
			final_context=_source_portal_provider.call("portal_context_for_actor_state_at_landing",int(settings.native_land_id),str(_source_field.get("source_asset")),id,actor_state,destination,str(context.get("own_arrival_policy","EXACT_POINT_ONLY")))
		else:final_context=portal_context(id)
		if not final_context is Dictionary or not _source_context_shape(final_context):
			problem="이동 준비 중 포탈 조건을 사용할 수 없게 되었습니다.";candidate.queue_free();proposed.close();return false
		for key: String in ["Portal","SourceLand","TargetTerritory","TargetLand"]:
			if final_context[key]!=context[key]:
				problem="이동 준비 중 원문 포탈 선언이 바뀌었습니다.";candidate.queue_free();proposed.close();return false
		final_context=_with_map_time_quote(final_context,actor_state)
		if not str(final_context.get("source_travel_hold","missing")).is_empty():
			problem="이동 직전 원문 조건 또는 잔여시간이 보류되었습니다.";candidate.queue_free();proposed.close();return false
	var entry_context: Dictionary=_entry_context(target_id,str(proposed.get("source_asset")),destination,actor_state,"",arrival_waive)
	var session_ready: bool=_prepare_map_session(entry_context,actor_state)
	mark=FRAME_HITCH.detail_next("land.commit_conditions",mark)
	if not session_ready:
		# Keep the evaluated entry reasons before closing the proposed field
		# clears its source asset identity.
		if id<0: _explain_arrival_hold(entry_context)
		candidate.queue_free()
		proposed.close()
		return false
	var physics: StaticBody2D=proposed.build_physics(world)
	physics.collision_layer=0; physics.process_mode=Node.PROCESS_MODE_DISABLED
	mark=FRAME_HITCH.detail_next("land.build_physics",mark)
	options.native_land_id=target_id; options.source_position=[destination.x+0.5,destination.y+0.5]
	var previous_options: Dictionary=OPTIONS.read()
	var previous_settings: Dictionary=settings.duplicate(true)
	var previous_entry: Dictionary=_active_entry_context.duplicate(true)
	var previous_state: Dictionary=_actor_state(world)
	if OPTIONS.write(options)!=OK:
		problem="목적지 위치를 저장하지 못해 현재 원문 필드를 보존합니다."
		candidate.queue_free(); physics.queue_free(); proposed.close(); return false
	var switched: bool=_switch_map_session(target_id,entry_context,actor_state,previous_options)
	mark=FRAME_HITCH.detail_next("land.switch_session",mark)
	if not switched:
		candidate.queue_free();physics.queue_free();proposed.close();return false
	# All fallible validation and the atomic checkpoint precede the commit.
	# The initial host snapshot/paused actors are retained across every hop.
	var previous_field: OriginalPlayableField=_source_field
	var previous_renderer: FieldRenderer=_renderer
	var previous_physics: StaticBody2D=_source_physics
	var previous_display: Dictionary={"visible":previous_renderer.visible,"mode":previous_renderer.process_mode,"layer":previous_physics.collision_layer,"physics_mode":previous_physics.process_mode}
	previous_renderer.hide(); previous_renderer.process_mode=Node.PROCESS_MODE_DISABLED
	previous_physics.collision_layer=0; previous_physics.process_mode=Node.PROCESS_MODE_DISABLED
	var leaving_buffs: Array=land_rule_values("RemoveBuffOnLeave") if int(settings.get("native_land_id",-1))!=target_id else []
	_source_field=proposed; _renderer=candidate; _source_physics=physics; settings=options
	world.field_map=proposed; world.field_renderer=candidate; world.field_physics=physics
	world.world_size=proposed.bounds.size; world.astar=proposed.astar
	world.player.clear_click_path(); world.player.set_touch_vector(Vector2.ZERO); world.player.velocity=Vector2.ZERO
	if is_instance_valid(world.world_interactions): world.world_interactions.cancel_gesture()
	world.player.global_position=position
	camera.limit_left=floori(proposed.bounds.position.x); camera.limit_top=floori(proposed.bounds.position.y)
	camera.limit_right=ceili(proposed.bounds.end.x); camera.limit_bottom=ceili(proposed.bounds.end.y)
	camera.reset_smoothing(); camera.force_update_scroll()
	var payment: Dictionary={"ok":true,"saved":false,"uncertain":false}
	if not save_changes.is_empty():payment=TRAVEL_PAYMENT.commit(world,save_changes)
	mark=FRAME_HITCH.detail_next("land.payment",mark)
	_last_source_transition=payment.duplicate(true)
	if not payment.get("ok",false) and not payment.get("uncertain",false):
		problem=str(payment.get("reason","이동 저장 실패"))
		_source_field=previous_field;_renderer=previous_renderer;_source_physics=previous_physics;settings=previous_settings
		world.field_map=previous_field;world.field_renderer=previous_renderer;world.field_physics=previous_physics
		world.world_size=previous_field.bounds.size;world.astar=previous_field.astar
		world.player.global_position=previous_position
		camera.limit_left=previous_camera.left;camera.limit_top=previous_camera.top;camera.limit_right=previous_camera.right;camera.limit_bottom=previous_camera.bottom
		camera.reset_smoothing();camera.force_update_scroll()
		previous_renderer.process_mode=previous_display.mode;previous_renderer.visible=previous_display.visible
		previous_physics.collision_layer=previous_display.layer;previous_physics.process_mode=previous_display.physics_mode
		candidate.queue_free();physics.queue_free();proposed.close()
		var saved_problem: String=problem
		var restored: bool=OPTIONS.write(previous_options)==OK
		if not previous_entry.is_empty() and _prepare_map_session(previous_entry,previous_state):
			restored=_switch_map_session(int(previous_settings.native_land_id),previous_entry,previous_state,previous_options) and restored
		else:restored=false
		problem=saved_problem
		if not restored:_renderer_problem("이동 저장 복원 중 시간/위치 상태를 계속할 수 없어 안전 복귀합니다.",previous_renderer)
		return false
	if payment.get("ok",false) and save_changes.has("gold"):world.set("gold",int(save_changes.gold))
	physics.collision_layer=4; physics.process_mode=Node.PROCESS_MODE_INHERIT
	_wire_renderer(candidate)
	if prepared_candidate != null: candidate.publish_prepared_arrival()
	candidate.process_mode=Node.PROCESS_MODE_INHERIT; candidate.show()
	mark=FRAME_HITCH.detail_next("land.publish_arrival",mark)
	world.field_minimap.configure(world,proposed); world.region_id=""; world.hud.set_map_name(str(proposed.data.map_name))
	mark=FRAME_HITCH.detail_next("land.minimap",mark)
	_attach_source_population(world,proposed)
	mark=FRAME_HITCH.now()
	if is_instance_valid(_notice): _notice.queue_free()
	_build_notice(world)
	_start_map_time_monitor(world)
	world.portal_cooldown=2.0
	mark=FRAME_HITCH.detail_next("land.notice",mark)
	if release_over_frames and previous_renderer.has_method("retire_step"): _left_land(world).take_map(previous_renderer)
	else: previous_renderer.queue_free()
	previous_physics.queue_free(); previous_field.close()
	mark=FRAME_HITCH.detail_next("land.release_previous",mark)
	if world.has_method("_refresh_regional_return_slots"):world.call("_refresh_regional_return_slots")
	FRAME_HITCH.detail("land.regional_slots",mark)
	if payment.get("uncertain",false):
		problem=str(payment.get("reason","이동 저장 결과 미확정 · 정상 저장 불러오기 필요"));return false
	if remove_buffs_on_leave(world,leaving_buffs)>0 and world.has_method("_update_hud"):world.call("_update_hud", "current523_aden_play_controller._commit_source_destination")
	elif save_changes.has("gold"):world.call("publish_wallet_hud", "current523_aden_play_controller._commit_source_destination")
	# GivenSpellClassID: this Land gives map skills (skill_catalog.map_spells).
	if not land_rule_values("GivenSpellClassID").is_empty() and is_instance_valid(world.get("hud")) and world.hud.has_method("show_message"):
		world.hud.show_message("이 지역의 맵 스킬을 사용할 수 있습니다 · 스킬 창")
	_last_source_transition["ok"]=true
	return true

func _source_context_shape(context: Dictionary) -> bool:
	for name: String in ["Portal","SourceLand","TargetTerritory","TargetLand"]:
		if not context.get(name) is Dictionary: return false
	var portal: Dictionary=context.Portal
	var territory: Dictionary=context.TargetTerritory
	for key: String in ["ID","SourceLandID","AssetID","TargetTerritoryID"]:
		if not SOURCE_TRAVEL._uint(portal.get(key),2147483647): return false
	for key: String in ["SourceX","SourceY"]:
		if not SOURCE_TRAVEL._uint(portal.get(key),65535): return false
	for key: String in ["ID","LandID","DescID"]:
		if not SOURCE_TRAVEL._uint(territory.get(key),2147483647): return false
	for key: String in ["StartX","StartY","EndX","EndY"]:
		if not SOURCE_TRAVEL._uint(territory.get(key),65535): return false
	for land: Dictionary in [context.SourceLand,context.TargetLand]:
		if not SOURCE_TRAVEL._uint(land.get("ID"),2147483647) or not land.get("AssetPath") is String: return false
	return true

func source_geographic_contract() -> Dictionary:
	if not active or not source_owned or settings.get("navigation_profile")!=OPTIONS.GENERIC or _source_field==null: return {}
	var world: Node=_world()
	if not is_instance_valid(world) or world.field_map!=_source_field: return {}
	var contract: Dictionary=_source_field.call("source_geographic_contract")
	contract.current_source_components=_source_field.coordinates.source_components(world.player.global_position)
	return contract
