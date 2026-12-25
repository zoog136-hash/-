extends RefCounted
## Own bounded map accounting. Source reset/recharge/account semantics are not inferred.
const WRITER=preload("res://scripts/skills/save_file_writer.gd")
const SERVER=preload("res://scripts/cards/source_collection_conditions.gd")
const CONDITIONS=preload("res://scripts/crafting/patch523_craft_conditions.gd")
const PATH="user://current523_map_time_v1.json"
const LOCK_PATH=PATH+".lock"
const REGISTRATION_PATH=PATH+".registered"
const PIN="2de8cebbcf486e5c2afa3e471ddc0cceeebe20ab8389916291eb24a5739ffa90"
## POLICY names the stored file format (save heads are checked against it)
## and stays; resets now follow RESET_POLICY.
const POLICY="OWN_BOUNDED_SOURCE_LIMIT_NO_AUTO_RESET_V1"
## LandTimeLimitGroup.ContentsResetScheduleTypeID (ContentsResetScheduleType:
## 1 Daily 일간, 11 WeeklyWed 주간, 24 DailyMidnight, 41 Monthly 월간,
## 52 Specific 특수, 62 WeeklyMon 주간(월요일)) refills a group's TimeLimit when
## its period changes, on the game calendar the dungeon pools already use
## (dungeon_play_service.period: the 05:00 KST day of quest_service). Time
## recharged above TimeLimit is kept. Specific has no period: never refilled.
const RESET_POLICY="SOURCE_CONTENTS_RESET_SCHEDULE_TYPE_V1"
const CLOCK=preload("res://scripts/quests/quest_service.gd")
const SCOPE_POLICY="OWN_SERVICE_REGION_WORLD_SHARED_LOCAL_CHARACTERS_V1"
const RECOVERY_POLICY="OWN_UNCLOSED_LEASE_OFFLINE_DEBIT_UNTIL_RECOVERY_OR_FIRST_EXHAUSTION_V1"
const MAX_FILE_BYTES=2*1024*1024
## A change holds the lock for milliseconds. One this old was left by an app that
## ended in between or by a full disk, whether or not its owner can be read. A
## phone runs one game at a time, and OS.is_process_running() knows only this
## game's own children there, so the age decides and not the process number.
const LEFTOVER_LOCK_SECONDS=10
const MAX_SCOPES=128
const MAX_SCOPE_GROUPS=256
const MAX_TOTAL_GROUPS=4096
const MAX_REQUEST_GROUPS=64
const MAX_SAFE_INTEGER=9007199254740991
const MAX_CLOCK_MS=4102444800000
var problem: String=""
var last_result: Dictionary={}
var _pid: int=0
var _world_id: int=0
var _token: String=""
var _owned_active: bool=false
var _busy: bool=false
var _mutex_token: String=""
var _observed_clock_ms: int=0
var _seen: Dictionary={}
var _seen_signature: String=""
## TWILIGHT 근사(근거 약함) (2026-11-17, 시간 충전석 LandTimeRecharger): the original rows say only
## RechargeLandTimeLimitGroupID + RechargeTime (3600 s) and the group's MaxRechargeTime.
## Read as the dungeon window already does (dungeon_play_service.recharge): charged time
## sits above TimeLimit, up to TimeLimit + MaxRechargeTime. Each group keeps the total it
## was ever recharged (recharged_ms) so another process can tell a recharge from a rollback.
var _recharge_ms: int=0

func configure(world: Node) -> bool:
	if not is_instance_valid(world):problem="map_time_world_unavailable";return false
	var identity: int=world.get_instance_id()
	if _owned_active and identity!=_world_id:problem="map_time_other_world_lease_active";return false
	_world_id=identity;_pid=OS.get_process_id()
	if _token.is_empty():_token=Crypto.new().generate_random_bytes(32).hex_encode()
	problem=""
	return true

func active() -> bool:
	return _owned_active

func quote(groups: Array, profile: Dictionary) -> Dictionary:
	if _world_id==0:return _remember(_result(false,"map_time_world_unavailable"))
	var request: Dictionary=_request(groups,profile)
	if not request.ok:return _remember(request)
	var clock: Dictionary=_clock()
	if not clock.ok:return _remember(clock)
	var loaded: Dictionary=_read_state(int(clock.now_ms))
	if not loaded.ok:return _remember(loaded)
	var projected: Dictionary=_project(loaded.state,int(clock.now_ms))
	if not projected.ok:return _remember(projected)
	if projected.owned and projected.charge.expired:
		return _remember(_result(false,"map_time_active_lease_expired",{"expired":true,"remaining_ms":0,"previous_lease_expired":true}))
	var ensured: Dictionary=_ensure_groups(projected.state,request,true)
	if not ensured.ok:return _remember(ensured)
	var view: Dictionary=_view(projected.state,request)
	view["orphan_recovery_projected"]=projected.orphan
	view["previous_lease_expired"]=projected.charge.expired
	view["prepared"]=not bool(ensured.added) and not bool(loaded.fresh)
	if not request.groups.is_empty() and int(view.remaining_ms)<=0:
		view["expired"]=true;return _remember(_result(false,"map_time_budget_exhausted",view))
	return _remember(_result(true,"",view))

func prepare(groups: Array, profile: Dictionary) -> Dictionary:
	return _change("prepare",0,groups,profile)

func switch_session(land_id: int, groups: Array, profile: Dictionary) -> Dictionary:
	return _change("end" if groups.is_empty() else "switch",land_id,groups,profile)

func pulse() -> bool:
	if not _owned_active:return true
	return bool(_change("pulse",0,[],{}).ok)

func end_session() -> Dictionary:
	return _change("end",0,[],{})

## TWILIGHT 근사: add amount_ms to one source group (same mutex, clock, head and
## rollback protection as every other change). Refuses when the group is full.
func recharge(group: Dictionary, profile: Dictionary, amount_ms: int) -> Dictionary:
	if not _integer(amount_ms,1,MAX_CLOCK_MS):return _remember(_result(false,"map_time_recharge_amount_invalid"))
	_recharge_ms=amount_ms
	var result: Dictionary=_change("recharge",0,[group],profile)
	_recharge_ms=0
	return result

static func cap_ms(source_group: Dictionary) -> int:
	return (int(source_group.get("TimeLimit",0))+maxi(0,int(source_group.get("MaxRechargeTime",0))))*1000

static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and CONDITIONS.integer(value,minimum,maximum)

func _result(ok: bool, reason: String="", extra: Dictionary={}) -> Dictionary:
	var result: Dictionary={"ok":ok,"reason":reason,"policy":POLICY,"reset_policy":RESET_POLICY,"scope_policy":SCOPE_POLICY,"orphan_recovery_policy":RECOVERY_POLICY,"definition_manifest_sha256":PIN,"remaining_ms":-1,"group_remaining_ms":{},"remaining_by_group":{},"active":_owned_active,"prepared":false,"committed":false,"expired":false,"save_error":OK}
	result.merge(extra,true)
	return result

func _remember(result: Dictionary) -> Dictionary:
	last_result=result.duplicate(true)
	problem=str(result.get("reason",""))
	return result

func _clock() -> Dictionary:
	var seconds: float=Time.get_unix_time_from_system()
	if not is_finite(seconds) or seconds<0 or seconds>float(MAX_CLOCK_MS)/1000.0:return _result(false,"map_time_clock_invalid")
	var now_ms: int=floori(seconds*1000.0)
	if not _integer(now_ms,0,MAX_CLOCK_MS) or now_ms<_observed_clock_ms:return _result(false,"map_time_clock_rollback")
	_observed_clock_ms=now_ms
	return {"ok":true,"now_ms":now_ms}

static func _scope_key(region: String, world_no: int) -> String:
	# Snapshot labels and character identities cannot create a fresh budget.
	return JSON.stringify([region,world_no],"",true,true).sha256_text()

static func _source_group(value: Variant) -> Dictionary:
	if not value is Dictionary or value.is_empty() or value.size()>32:return {}
	var row: Dictionary={}
	for key: Variant in value:
		if not key is String or key.is_empty() or key.length()>128 or key.to_utf8_buffer().has(0) or not _integer(value[key],-2147483648,2147483647):return {}
		row[key]=int(value[key])
	for key: String in ["ID","DescID","ContentsResetScheduleTypeID","TimeLimit","MaxRechargeTime","StartDateTimeID","EndDateTimeID","ServiceTypeID"]:
		if not row.has(key):return {}
	if row.ID<1 or row.ServiceTypeID!=13 or row.TimeLimit<1:return {}
	var text: String=JSON.stringify(row,"",true,true)
	if text.to_utf8_buffer().size()>4096:return {}
	return {"id":int(row.ID),"source_group":row,"source_group_sha256":text.sha256_text(),"initial_ms":int(row.TimeLimit)*1000,"cap_ms":cap_ms(row)}

func _request(groups: Array, profile: Dictionary) -> Dictionary:
	if groups.size()>MAX_REQUEST_GROUPS:return _result(false,"map_time_too_many_groups")
	if groups.is_empty():return {"ok":true,"groups":[],"profile":{},"scope_key":""}
	if not SERVER.valid_context(profile) or not _integer(profile.get("WorldNo"),1,2147483647):return _result(false,"map_time_server_context_required")
	var region: String=profile.ServiceRegionCode
	if region.length()>64 or region.to_utf8_buffer().has(0):return _result(false,"map_time_server_context_required")
	var selected: Dictionary={"source_snapshot":profile.source_snapshot,"ServiceRegionCode":region,"WorldNo":int(profile.WorldNo)}
	var by_id: Dictionary={}
	for value: Variant in groups:
		var group: Dictionary=_source_group(value)
		if group.is_empty():return _result(false,"map_time_source_group_invalid_or_service_type_unsupported")
		var key: String=str(group.id)
		if by_id.has(key) and by_id[key].source_group_sha256!=group.source_group_sha256:return _result(false,"map_time_source_group_conflict")
		by_id[key]=group
	var ids: Array=by_id.keys();ids.sort()
	var ordered: Array=[]
	for id: String in ids:ordered.append(by_id[id])
	return {"ok":true,"groups":ordered,"profile":selected,"scope_key":_scope_key(region,int(selected.WorldNo))}

static func _fresh(now_ms: int) -> Dictionary:
	return {"schema":1,"policy":POLICY,"scope_policy":SCOPE_POLICY,"definition_manifest_sha256":PIN,"revision":0,"clock_highwater_ms":now_ms,"scopes":{},"lease":{}}

func _document_problem(state: Variant) -> String:
	if not state is Dictionary or state.get("schema")!=1 or state.get("policy")!=POLICY or state.get("scope_policy")!=SCOPE_POLICY:return "map_time_state_invalid"
	if state.get("definition_manifest_sha256")!=PIN:return "map_time_definition_identity_mismatch"
	if not _integer(state.get("revision"),0,MAX_SAFE_INTEGER-1) or not _integer(state.get("clock_highwater_ms"),0,MAX_CLOCK_MS) or not state.get("scopes") is Dictionary or state.scopes.size()>MAX_SCOPES or not state.get("lease") is Dictionary:return "map_time_state_invalid"
	var total: int=0
	for key: Variant in state.scopes:
		var scope: Variant=state.scopes[key]
		if not key is String or not scope is Dictionary or not scope.get("ServiceRegionCode") is String or scope.ServiceRegionCode.is_empty() or scope.ServiceRegionCode.length()>64 or scope.ServiceRegionCode.to_utf8_buffer().has(0) or not _integer(scope.get("WorldNo"),1,2147483647):return "map_time_scope_invalid"
		if key!=_scope_key(scope.ServiceRegionCode,int(scope.WorldNo)) or not scope.get("groups") is Dictionary or scope.groups.size()>MAX_SCOPE_GROUPS:return "map_time_scope_invalid"
		total+=scope.groups.size()
		if total>MAX_TOTAL_GROUPS:return "map_time_state_too_large"
		for group_key: Variant in scope.groups:
			var stored: Variant=scope.groups[group_key]
			if not group_key is String or not stored is Dictionary:return "map_time_group_invalid"
			var source: Dictionary=_source_group(stored.get("source_group"))
			if source.is_empty() or group_key!=str(source.id) or stored.get("source_group_sha256")!=source.source_group_sha256 or stored.get("initial_ms")!=source.initial_ms or not _integer(stored.get("remaining_ms"),0,int(source.cap_ms)) or (stored.has("recharged_ms") and not _integer(stored.recharged_ms,1,MAX_SAFE_INTEGER)):return "map_time_group_definition_or_budget_invalid"
			if int(stored.remaining_ms)>int(source.initial_ms) and not stored.has("recharged_ms"):return "map_time_group_definition_or_budget_invalid"
			if stored.has("period") and not _integer(stored.period,-1,MAX_SAFE_INTEGER):return "map_time_group_definition_or_budget_invalid"
	var lease: Dictionary=state.lease
	if lease.is_empty():return ""
	if not _integer(lease.get("owner_pid"),1,2147483647) or not _integer(lease.get("world_instance_id"),1,MAX_SAFE_INTEGER) or not lease.get("owner_token") is String or lease.owner_token.length()!=64 or not lease.owner_token.is_valid_hex_number(false):return "map_time_lease_invalid"
	if not lease.get("scope_key") is String or not state.scopes.has(lease.scope_key) or not _integer(lease.get("land_id"),0,2147483647) or not _integer(lease.get("started_at_ms"),0,int(state.clock_highwater_ms)) or not _integer(lease.get("charged_through_ms"),int(lease.started_at_ms),int(state.clock_highwater_ms)):return "map_time_lease_invalid"
	if not lease.get("server_profile") is Dictionary or not SERVER.valid_context(lease.server_profile) or not _integer(lease.server_profile.get("WorldNo"),1,2147483647) or lease.scope_key!=_scope_key(lease.server_profile.ServiceRegionCode,int(lease.server_profile.WorldNo)):return "map_time_lease_invalid"
	if not lease.get("group_ids") is Array or lease.group_ids.is_empty() or lease.group_ids.size()>MAX_REQUEST_GROUPS:return "map_time_lease_invalid"
	var seen: Dictionary={}
	for id: Variant in lease.group_ids:
		if not _integer(id,1,2147483647) or seen.has(str(int(id))) or not state.scopes[lease.scope_key].groups.has(str(int(id))):return "map_time_lease_invalid"
		seen[str(int(id))]=true
	return ""

func _rollback_problem(state: Dictionary, signature: String) -> String:
	if _seen.is_empty():return ""
	if state.revision<_seen.revision or state.clock_highwater_ms<_seen.clock_highwater_ms:return "map_time_state_rollback"
	if state.revision==_seen.revision and signature!=_seen_signature:return "map_time_state_changed_without_revision"
	for scope_key: String in _seen.scopes:
		if not state.scopes.has(scope_key):return "map_time_registered_budget_missing"
		for id: String in _seen.scopes[scope_key].groups:
			var old: Dictionary=_seen.scopes[scope_key].groups[id]
			var current: Dictionary=state.scopes[scope_key].groups.get(id,{})
			if current.is_empty() or current.source_group_sha256!=old.source_group_sha256 or current.initial_ms!=old.initial_ms or int(current.get("recharged_ms",0))<int(old.get("recharged_ms",0)):return "map_time_registered_budget_rollback"
			# A refill is only a new reset period (never an older one).
			if int(current.get("period",-1))<int(old.get("period",-1)):return "map_time_registered_budget_rollback"
			if int(current.get("period",-1))==int(old.get("period",-1)) and int(current.remaining_ms)-int(old.remaining_ms)>int(current.get("recharged_ms",0))-int(old.get("recharged_ms",0)):return "map_time_registered_budget_rollback"
	return ""

func _observe(state: Dictionary, signature: String) -> void:
	_seen=state.duplicate(true);_seen_signature=signature
	_observed_clock_ms=maxi(_observed_clock_ms,int(state.clock_highwater_ms))

func _read_state(now_ms: int) -> Dictionary:
	if not FileAccess.file_exists(PATH):
		if not _seen.is_empty() or not _never_saved():return _result(false,"map_time_registered_state_missing")
		return {"ok":true,"state":_fresh(now_ms),"fresh":true}
	var file:=FileAccess.open(PATH,FileAccess.READ)
	if file==null:return _result(false,"map_time_state_read_failed",{"save_error":FileAccess.get_open_error()})
	if file.get_length()<2 or file.get_length()>MAX_FILE_BYTES:file.close();return _result(false,"map_time_state_size_invalid")
	var text: String=file.get_as_text();file.close()
	var parser:=JSON.new()
	if parser.parse(text)!=OK:return _result(false,"map_time_state_corrupt")
	var state: Variant=parser.data
	var reason: String=_document_problem(state)
	if not reason.is_empty():return _result(false,reason)
	if now_ms<int(state.clock_highwater_ms):return _result(false,"map_time_clock_rollback")
	var signature: String=text.sha256_text()
	reason=_head_problem(state,signature)
	if not reason.is_empty():return _result(false,reason)
	reason=_rollback_problem(state,signature)
	if not reason.is_empty():return _result(false,reason)
	_observe(state,signature)
	return {"ok":true,"state":state,"fresh":false}

## The very first change ended before its ledger was written: no head yet, or the
## head of revision 1. Nothing was ever spent, so nothing is refunded.
static func _never_saved() -> bool:
	var path: String=REGISTRATION_PATH.path_join("head.json")
	if not FileAccess.file_exists(path):return true
	var parser:=JSON.new()
	return parser.parse(FileAccess.get_file_as_string(path))==OK and parser.data is Dictionary and parser.data.get("revision")==1.0

func _head_problem(state: Dictionary, signature: String) -> String:
	var file:=FileAccess.open(REGISTRATION_PATH.path_join("head.json"),FileAccess.READ)
	if file==null:return "map_time_registration_head_missing"
	if file.get_length()>4096:file.close();return "map_time_registration_head_invalid"
	var parser:=JSON.new()
	var cut_short: bool=parser.parse(file.get_as_text())!=OK
	file.close()
	# The head is written before the ledger. Cut short, or one change ahead, it
	# shows an app that ended in between: the ledger is the last complete one. Its
	# open lease is still charged from there, so nothing is refunded.
	if cut_short:return ""
	var head: Variant=parser.data
	if not head is Dictionary or head.get("schema")!=1 or head.get("policy")!=POLICY or head.get("definition_manifest_sha256")!=PIN:return "map_time_registration_head_invalid"
	if head.get("revision")==state.revision+1:return ""
	if head.get("revision")!=state.revision or head.get("clock_highwater_ms")!=state.clock_highwater_ms or head.get("state_sha256")!=signature:return "map_time_registration_head_mismatch_or_rollback"
	return ""

func _owns(lease: Dictionary) -> bool:
	return not lease.is_empty() and lease.owner_pid==_pid and lease.owner_token==_token and lease.world_instance_id==_world_id

static func _charge(state: Dictionary, now_ms: int) -> Dictionary:
	var lease: Dictionary=state.lease
	var groups: Dictionary=state.scopes[lease.scope_key].groups
	var remaining: int=MAX_SAFE_INTEGER
	for id: Variant in lease.group_ids:remaining=mini(remaining,int(groups[str(int(id))].remaining_ms))
	var elapsed: int=now_ms-int(lease.charged_through_ms)
	var charged: int=mini(elapsed,remaining)
	for id: Variant in lease.group_ids:groups[str(int(id))].remaining_ms=int(groups[str(int(id))].remaining_ms)-charged
	var expired: bool=elapsed>=remaining
	if expired:state.lease={}
	else:state.lease.charged_through_ms=now_ms
	return {"elapsed_ms":elapsed,"charged_ms":charged,"expired":expired}

func _project(state: Dictionary, now_ms: int) -> Dictionary:
	var next: Dictionary=state.duplicate(true)
	var lease: Dictionary=next.lease
	var own: bool=_owns(lease)
	if _owned_active and not own:return _result(false,"map_time_owned_lease_missing_or_changed")
	if lease.is_empty():
		_reset_periods(next,now_ms)
		return {"ok":true,"state":next,"owned":false,"orphan":false,"charge":{"expired":false,"charged_ms":0,"elapsed_ms":0}}
	var charge: Dictionary=_charge(next,now_ms)
	if not own:next.lease={}
	_reset_periods(next,now_ms)
	return {"ok":true,"state":next,"owned":own,"orphan":not own,"charge":charge}

func _ensure_groups(state: Dictionary, request: Dictionary, allow_new: bool) -> Dictionary:
	if request.groups.is_empty():return {"ok":true,"added":false}
	var added: bool=false
	if not state.scopes.has(request.scope_key):
		if not allow_new:return _result(false,"map_time_groups_not_prepared")
		if state.scopes.size()>=MAX_SCOPES:return _result(false,"map_time_scope_limit")
		state.scopes[request.scope_key]={"ServiceRegionCode":request.profile.ServiceRegionCode,"WorldNo":request.profile.WorldNo,"groups":{}}
	var stored: Dictionary=state.scopes[request.scope_key].groups
	var total: int=0
	for scope: Dictionary in state.scopes.values():total+=scope.groups.size()
	for group: Dictionary in request.groups:
		var key: String=str(group.id)
		if stored.has(key):
			# A stored row read back from JSON holds floats; compare its integer form.
			if stored[key].source_group_sha256!=group.source_group_sha256 or _source_group(stored[key].source_group).get("source_group",{})!=group.source_group or int(stored[key].initial_ms)!=int(group.initial_ms):return _result(false,"map_time_source_group_definition_mismatch")
			continue
		if not allow_new:return _result(false,"map_time_groups_not_prepared")
		if stored.size()>=MAX_SCOPE_GROUPS or total>=MAX_TOTAL_GROUPS:return _result(false,"map_time_group_limit")
		stored[key]={"source_group":group.source_group.duplicate(true),"source_group_sha256":group.source_group_sha256,"initial_ms":group.initial_ms,"remaining_ms":group.initial_ms,
			"period":reset_period(int(group.source_group.ContentsResetScheduleTypeID),int(state.clock_highwater_ms))}
		added=true;total+=1
	return {"ok":true,"added":added}

## Reset period key of a ContentsResetScheduleType at now_ms (-1: no reset).
static func reset_period(type_id: int, now_ms: int) -> int:
	var now: int=floori(float(now_ms)/1000.0)
	var day: int=CLOCK.korean_daily_key(now)
	match type_id:
		1:return day
		24:return floori(float(now+9*3600)/86400.0)
		11:return floori(float(day-6)/7.0)
		62:return floori(float(day-4)/7.0)
		41:
			var t: Dictionary=Time.get_datetime_dict_from_unix_time(now+4*3600)
			return int(t.year)*12+int(t.month)
	return -1

## Refills every stored group whose reset period moved on. A group stored
## before resets were applied starts its period now (no refill until the next).
static func _reset_periods(state: Dictionary, now_ms: int) -> void:
	for scope: Dictionary in state.scopes.values():
		for stored: Dictionary in scope.groups.values():
			var period: int=reset_period(int(stored.source_group.get("ContentsResetScheduleTypeID",0)),now_ms)
			if not stored.has("period"):
				stored["period"]=period
			elif period>int(stored.period):
				stored.period=period
				stored.remaining_ms=maxi(int(stored.remaining_ms),int(stored.initial_ms))

func _view(state: Dictionary, request: Dictionary) -> Dictionary:
	var balances: Dictionary={}
	var remaining: int=-1
	var source_groups: Array=[]
	for group: Dictionary in request.groups:
		var balance: int=int(state.scopes[request.scope_key].groups[str(group.id)].remaining_ms)
		balances[str(group.id)]=balance
		remaining=balance if remaining<0 else mini(remaining,balance)
		source_groups.append(group.source_group.duplicate(true))
	return {"remaining_ms":remaining,"group_remaining_ms":balances,"remaining_by_group":balances.duplicate(true),"source_groups":source_groups,"scope_key":request.scope_key,"server_profile":request.profile.duplicate(true),"no_requested_time_group":request.groups.is_empty()}

## Entering a map without a time limit ends the own lease. Without one there is
## nothing to pay, so a lock, clock or ledger that cannot be used now must not
## close every map. The ledger is left as it is: a map with a time limit is
## still refused, and an earlier run's open lease is settled by the next change.
func _change(kind: String, land_id: int, groups: Array, profile: Dictionary) -> Dictionary:
	var result: Dictionary=_apply_change(kind,land_id,groups,profile)
	if kind!="end" or result.ok or _owned_active:return result
	return _remember(_result(true,"",{"settlement_deferred":str(result.reason)}))

func _apply_change(kind: String, land_id: int, groups: Array, profile: Dictionary) -> Dictionary:
	if _world_id==0:return _remember(_result(false,"map_time_world_unavailable"))
	if _busy:return _remember(_result(false,"map_time_operation_busy"))
	var request: Dictionary=_request(groups,profile)
	if not request.ok:return _remember(request)
	if kind=="switch" and not _integer(land_id,0,2147483647):return _remember(_result(false,"map_time_land_invalid"))
	if kind=="recharge" and (request.groups.size()!=1 or _recharge_ms<=0):return _remember(_result(false,"map_time_recharge_request_invalid"))
	_busy=true
	var locked: Dictionary=_acquire_mutex()
	if not locked.ok:_busy=false;return _remember(locked)
	var clock: Dictionary=_clock()
	if not clock.ok:return _finish(clock)
	var now_ms: int=int(clock.now_ms)
	var loaded: Dictionary=_read_state(now_ms)
	if not loaded.ok:return _finish(loaded)
	var projected: Dictionary=_project(loaded.state,now_ms)
	if not projected.ok:return _finish(projected)
	var next: Dictionary=projected.state
	if kind in ["prepare","switch"] and projected.owned and projected.charge.expired:return _finish(_result(false,"map_time_active_lease_expired",{"expired":true,"remaining_ms":0}))
	if kind in ["prepare","switch"]:
		var ensured: Dictionary=_ensure_groups(next,request,kind=="prepare")
		if not ensured.ok:return _finish(ensured)
		var target: Dictionary=_view(next,request)
		if not request.groups.is_empty() and int(target.remaining_ms)<=0:
			target["expired"]=true;return _finish(_result(false,"map_time_budget_exhausted",target))
	var recharged: int=0
	if kind=="recharge":
		var added: Dictionary=_ensure_groups(next,request,true)
		if not added.ok:return _finish(added)
		var group: Dictionary=request.groups[0]
		var stored: Dictionary=next.scopes[request.scope_key].groups[str(group.id)]
		var before: int=int(stored.remaining_ms)
		if before>=int(group.cap_ms):
			var full: Dictionary=_view(next,request);full["cap_ms"]=int(group.cap_ms)
			return _finish(_result(false,"map_time_recharge_full",full))
		recharged=mini(int(group.cap_ms)-before,_recharge_ms)
		if int(stored.get("recharged_ms",0))>MAX_SAFE_INTEGER-recharged:return _finish(_result(false,"map_time_recharge_counter_exhausted"))
		stored.remaining_ms=before+recharged
		stored["recharged_ms"]=int(stored.get("recharged_ms",0))+recharged
	if kind=="switch":
		var ids: Array=[]
		for group: Dictionary in request.groups:ids.append(int(group.id))
		next.lease={"owner_pid":_pid,"owner_token":_token,"world_instance_id":_world_id,"scope_key":request.scope_key,"land_id":land_id,"group_ids":ids,"server_profile":request.profile.duplicate(true),"started_at_ms":now_ms,"charged_through_ms":now_ms}
	elif kind=="end":next.lease={}
	if loaded.fresh and request.groups.is_empty() and loaded.state.lease.is_empty():return _finish(_result(true,"",_view(next,request)))
	if kind=="end" and loaded.state.lease.is_empty():return _finish(_result(true,"",_view(next,request)))
	if not _integer(next.revision,0,MAX_SAFE_INTEGER-2):return _finish(_result(false,"map_time_revision_exhausted"))
	next.revision=int(next.revision)+1;next.clock_highwater_ms=now_ms
	var reason: String=_document_problem(next)
	if not reason.is_empty():return _finish(_result(false,reason))
	var text: String=JSON.stringify(next,"",true,true)
	if text.to_utf8_buffer().size()>MAX_FILE_BYTES:return _finish(_result(false,"map_time_state_too_large"))
	if not DirAccess.dir_exists_absolute(REGISTRATION_PATH):
		var registration_error: Error=DirAccess.make_dir_absolute(REGISTRATION_PATH)
		if registration_error!=OK:return _finish(_result(false,"map_time_registration_failed",{"save_error":registration_error}))
	# Advance the head first: an interrupted replacement holds rather than refunds.
	var signature: String=text.sha256_text()
	var error: Error=WRITER.write(REGISTRATION_PATH.path_join("head.json"),{"schema":1,"policy":POLICY,"definition_manifest_sha256":PIN,"revision":next.revision,"clock_highwater_ms":now_ms,"state_sha256":signature})
	if error!=OK:return _finish(_result(false,"map_time_registration_head_save_failed",{"save_error":error}))
	error=WRITER.write_text(PATH,text)
	if error!=OK:return _finish(_result(false,"map_time_save_failed",{"save_error":error}))
	_observe(next,signature)
	_owned_active=_owns(next.lease)
	var view: Dictionary=_view(next,request)
	if kind=="recharge":view.merge({"recharged_ms":recharged,"cap_ms":int(request.groups[0].cap_ms)},true)
	view.merge({"active":_owned_active,"prepared":kind=="prepare","committed":true,"recovered_orphan":projected.orphan,"previous_lease_expired":projected.charge.expired,"charged_ms":projected.charge.charged_ms},true)
	if kind=="pulse" and projected.charge.expired:
		view["expired"]=true;view["remaining_ms"]=0;return _finish(_result(false,"map_time_active_lease_expired",view))
	return _finish(_result(true,"",view))

func _mutex_owner() -> Dictionary:
	var file:=FileAccess.open(LOCK_PATH.path_join("owner.json"),FileAccess.READ)
	if file==null:return {}
	if file.get_length()<2 or file.get_length()>4096:file.close();return {}
	var parser:=JSON.new()
	var parsed: bool=parser.parse(file.get_as_text())==OK;file.close()
	var value: Variant=parser.data if parsed else null
	if not value is Dictionary or not _integer(value.get("pid"),1,2147483647) or not _integer(value.get("world_id"),1,MAX_SAFE_INTEGER) or not value.get("token") is String or value.token.length()!=64 or not value.token.is_valid_hex_number(false):return {}
	return value

## Seconds since `path` was last written; a time ahead of the clock counts too.
static func _age(path: String) -> int:
	var written: int=FileAccess.get_modified_time(path)
	return absi(int(Time.get_unix_time_from_system())-written) if written>0 else 0

static func _lock_age() -> int:
	var owner_path: String=LOCK_PATH.path_join("owner.json")
	return _age(owner_path if FileAccess.file_exists(owner_path) else LOCK_PATH)

## `owner` is {} when it cannot be read.
func _reclaim_leftover_mutex(owner: Dictionary) -> Error:
	# A guard serializes reclamation. An interrupted one is a leftover itself.
	var guard: String=LOCK_PATH.path_join("reclaim")
	if DirAccess.dir_exists_absolute(guard) and _age(guard)>=LEFTOVER_LOCK_SECONDS:_remove_guard(guard)
	var error: Error=DirAccess.make_dir_absolute(guard)
	if error!=OK:return error
	var token: String=Crypto.new().generate_random_bytes(32).hex_encode()
	error=WRITER.write(guard.path_join("owner.json"),{"pid":_pid,"token":token,"world_id":_world_id})
	if error!=OK:_remove_guard(guard);return error
	# Another process may have taken it over since: its owner is another or new.
	# (Without an owner file the age is gone: the guard touched the directory.)
	var owner_path: String=LOCK_PATH.path_join("owner.json")
	if _mutex_owner()!=owner or (FileAccess.file_exists(owner_path) and _age(owner_path)<LEFTOVER_LOCK_SECONDS):
		_remove_guard(guard)
		return ERR_BUSY
	for path: String in [LOCK_PATH.path_join("owner.json.tmp"),LOCK_PATH.path_join("owner.json"),guard.path_join("owner.json.tmp"),guard.path_join("owner.json")]:
		if FileAccess.file_exists(path):
			error=DirAccess.remove_absolute(path)
			if error!=OK:return error
	error=DirAccess.remove_absolute(guard)
	return DirAccess.remove_absolute(LOCK_PATH) if error==OK else error

static func _remove_guard(guard: String) -> void:
	for name: String in ["owner.json.tmp","owner.json"]:
		if FileAccess.file_exists(guard.path_join(name)):DirAccess.remove_absolute(guard.path_join(name))
	DirAccess.remove_absolute(guard)

func _acquire_mutex() -> Dictionary:
	if not _mutex_token.is_empty():
		var cleanup: Error=_release_mutex()
		if cleanup!=OK:return _result(false,"map_time_mutex_cleanup_required",{"save_error":cleanup})
	var error: Error=DirAccess.make_dir_absolute(LOCK_PATH)
	if error!=OK:
		if not DirAccess.dir_exists_absolute(LOCK_PATH):return _result(false,"map_time_mutex_create_failed",{"save_error":error})
		var owner: Dictionary=_mutex_owner()
		if _lock_age()<LEFTOVER_LOCK_SECONDS:return _result(false,"map_time_mutex_owner_unconfirmed" if owner.is_empty() else "map_time_mutex_held_by_live_process")
		error=_reclaim_leftover_mutex(owner)
		if error!=OK:return _result(false,"map_time_stale_mutex_reclaim_held",{"save_error":error})
		error=DirAccess.make_dir_absolute(LOCK_PATH)
		if error!=OK:return _result(false,"map_time_mutex_busy",{"save_error":error})
	_mutex_token=Crypto.new().generate_random_bytes(32).hex_encode()
	error=WRITER.write(LOCK_PATH.path_join("owner.json"),{"pid":_pid,"token":_mutex_token,"owner_token":_token,"world_id":_world_id})
	if error!=OK:
		_release_mutex();return _result(false,"map_time_mutex_owner_save_failed",{"save_error":error})
	return {"ok":true}

func _release_mutex() -> Error:
	if _mutex_token.is_empty():return OK
	if not DirAccess.dir_exists_absolute(LOCK_PATH):_mutex_token="";return OK
	var owner_path: String=LOCK_PATH.path_join("owner.json")
	if FileAccess.file_exists(owner_path):
		var owner: Dictionary=_mutex_owner()
		# One that cannot be read is this lock's own, cut short while it was written.
		if not owner.is_empty() and (owner.pid!=_pid or owner.token!=_mutex_token or owner.world_id!=_world_id):return ERR_BUSY
	for path: String in [owner_path+".tmp",owner_path]:
		if FileAccess.file_exists(path):
			var remove_error: Error=DirAccess.remove_absolute(path)
			if remove_error!=OK:return remove_error
	var directory_error: Error=DirAccess.remove_absolute(LOCK_PATH)
	if directory_error==OK:_mutex_token=""
	return directory_error

func _finish(result: Dictionary) -> Dictionary:
	var error: Error=_release_mutex()
	_busy=false
	# A completed ledger replacement remains completed if mutex cleanup fails.
	if error!=OK:result["mutex_release_error"]=error
	return _remember(result)
