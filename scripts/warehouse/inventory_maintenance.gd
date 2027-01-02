extends RefCounted
## Automatic inventory maintenance.
## - Original 523 스케줄(AutoSchedule) return route (schedule_return.gd): the
##   only automatic route. This object is its host: every world effect is below.
## - Manual: the player's explicit one-shot maintenance at an existing, verified
##   local portal (arm → walk → before_portal) and the registered deposit/sale.
## - Removed 2026-12-10 (coordinator-approved, phase (a)-2): the TWILIGHT
##   automatic portal policy ("AUTO 중 게임 날짜당 1회 정비",
##   `twilight_existing_auto_day_once_v1`) and its no-route fallback block.
##   Saves that still carry its `automatic` field load; the field is ignored
##   and dropped (LEGACY_AUTOMATIC_FIELD).
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const REGIONAL_RETURN = preload("res://scripts/quickslots/regional_return.gd")
const SHOP = preload("res://scripts/shop/source523_shop_runtime.gd")
## The one game calendar (05:00 Korea time) of every daily reset.
const QUEST_CALENDAR = preload("res://scripts/quests/quest_service.gd")
## Bag names the existing inventory readout never shows as a slot
## (lineage_inventory_ui.WALLET_ONLY) plus the 아데나 wallet.
const WALLET_ONLY: Array[String] = ["아데나","다이아","마일리지","수호석"]
## The removed automatic portal policy's save field (see the header).
const LEGACY_AUTOMATIC_FIELD: String = "automatic"
## The existing merchant quote's own "not enough currency" refusal
## (source523_shop_runtime.quote_merchant): CancelByLackCost.
const SHOP_LACK_COST: String = "NPC 구매 재화 부족"
var internal_mode_change: bool = false
var reconnect_wait: bool = false
var next_automatic_check_ms: int = 0
var owner_reference: WeakRef
var owner:
	get: return owner_reference.get_ref() if owner_reference != null else null
var world: Node
var paused: bool = false
var status: String = ""
var deadline_ms: int = 0
var walking_target: Vector2 = Vector2.INF
var test_unix_time: Callable
# Session only. A saved hunt_category is a time counter, not proof that
# this AUTO session came from the confirmed schedule start button.
var schedule_started: bool = false
var schedule_report = preload("res://scripts/warehouse/schedule_report.gd").new()
var schedule_machine = SCHEDULE.new()
## Tests may inject the original-table projection; the game reads the tables.
var schedule_definitions_override: Variant = null
var schedule_step_listener: Callable
var next_schedule_step_ms: int = 0
var _schedule_definitions: Dictionary = {}

func configure(service) -> void:
	owner_reference = weakref(service)
	world = service.world
	schedule_machine.configure(self)

static func valid(raw: Variant) -> bool:
	if not raw is Dictionary: return false
	if raw.is_empty(): return true
	for key: String in ["armed","deposit","sell"]:
		if not raw.get(key) is bool: return false
	for key: String in ["map_id","portal_id","rules_sha"]:
		if not raw.get(key) is String: return false
	for key: String in ["revision","run_id","completed_run_id","armed_unix","completed_unix","timeout_seconds"]:
		var value: Variant = raw.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)) or value < 0 or value > 9007199254740991.0: return false
	# The removed automatic portal policy's field (any shape) no longer decides
	# whether a save loads; it is dropped on restore (strip_legacy).
	# Added 2026-12-10; saves without it load as a disabled schedule.
	if not SCHEDULE.valid(raw.get("schedule",{})): return false
	if raw.run_id < raw.completed_run_id or raw.timeout_seconds < 1 or raw.timeout_seconds > 600: return false
	if raw.armed and (raw.run_id <= raw.completed_run_id or raw.map_id.is_empty() or raw.portal_id.is_empty() or not (raw.deposit or raw.sell)): return false
	return true

## Drops the removed automatic portal policy's field from a maintenance save.
static func strip_legacy(maintenance: Variant) -> bool:
	if not maintenance is Dictionary or not maintenance.has(LEGACY_AUTOMATIC_FIELD): return false
	maintenance.erase(LEGACY_AUTOMATIC_FIELD)
	return true

func _scope(state: Dictionary) -> String:
	return JSON.stringify(owner._canonical([state.get("deposit",[]),state.get("sell",[]),state.get("source_only",false),state.get("native_prices",{}),owner.source_rules.fingerprint()])).sha256_text()

func mode_changed(enabled: bool) -> void:
	if internal_mode_change: return
	next_automatic_check_ms = 0
	# A death turns AUTO off too; that is the schedule's ReturnByDead /
	# CancelByDead (schedule_after_death), not the player's CancelByUserInput.
	if not enabled:
		var was_running: bool = schedule_started
		schedule_started = false
		potion_waived = false
		if not is_instance_valid(world) or int(world.hp) > 0:
			var schedule: Dictionary = schedule_settings()
			var started: bool = schedule[SCHEDULE.STARTED]
			gem_consent.clear()
			# Explicitly stopping a paid hunt must not bill its remaining
			# seconds to a later ordinary AUTO session. Keep time_used.
			if schedule.phase == "idle" and (started or (was_running and int(schedule.hunt_category) > 0)):
				schedule.hunt_category = 0
				_time_last_unix = 0
				_schedule_in_memory(SCHEDULE.ended(schedule))
			schedule_machine.user_stopped(schedule)
			if (was_running or started) and schedule_report.active:
				schedule_report.step(_now(),"cancel",{"report":SCHEDULE.CANCEL_USER_INPUT})
	else:
		schedule_machine.paused = false
		schedule_machine.status = ""
		# AUTO by hand is not the reviewed run (a start sets its own after this).
		gem_consent.clear()
		# 스케줄 시작 전 부족한 소모품 구매 먼저 시작 (schedule start = AUTO on).
		if schedule_enabled() and not reconnect_wait:
			var no_way_back: String = TOWER_RETURN.warning(world) if is_instance_valid(world) else ""
			if not no_way_back.is_empty(): schedule_message(no_way_back)
			schedule_machine.start_buy(schedule_settings())
			# AUTO switched on by hand without an HP potion is the player's own
			# answer to 43941: the settings screen's route hunts on without one.
			if not schedule_has_potion(): potion_waived = true
	if settings().armed:
		_pause("자동 사냥을 직접 바꿔 정비를 멈췄습니다")
	elif enabled:
		reconnect_wait = false
		paused = false

func _set_auto(enabled: bool) -> void:
	internal_mode_change = true
	world.player.set_auto_enabled(enabled)
	internal_mode_change = false

## The removed automatic portal policy never runs: always false (kept so
## callers and saved-policy checks read "off").
func automatic_enabled() -> bool:
	return false

## Hunting-frame consumer: only the original schedule route is automatic.
func try_automatic() -> bool:
	var schedule: Dictionary = owner.state.get("maintenance",{}).get("schedule",{})
	if not schedule.get("enabled",false): return false
	if _away_unsettled(): return false
	if schedule.get("phase","idle") != "idle": return not schedule_machine.paused
	if schedule_machine.paused or reconnect_wait or owner.busy or not world.player.auto_enabled: return false
	if Time.get_ticks_msec() < next_automatic_check_ms: return false
	next_automatic_check_ms = Time.get_ticks_msec()+500
	if world.player.has_manual_movement() or world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held(): return false
	return schedule_machine.try_return(schedule_settings())

func fresh() -> Dictionary:
	return {"armed":false,"deposit":true,"sell":true,"map_id":"","portal_id":"","revision":0,"rules_sha":"","run_id":0,"completed_run_id":0,"armed_unix":0,"completed_unix":0,"timeout_seconds":120}

func settings() -> Dictionary:
	return owner.state.get("maintenance",fresh()).duplicate(true)

func _now() -> int:
	return int(test_unix_time.call()) if test_unix_time.is_valid() else int(Time.get_unix_time_from_system())

func on_restore() -> void:
	schedule_report.reset()
	schedule_started = false
	_before_start = null
	_potion_key = ""
	_potion_level = 0
	_potion_revision = -1
	reset_session()
	if owner.state.has("maintenance") and strip_legacy(owner.state.maintenance): print("MAINTENANCE_LEGACY_AUTOMATIC_DROPPED")
	# CancelByDisconnected: a schedule started in the 스케줄 window does not
	# outlive its session. The settings screen's route keeps waiting for AUTO.
	var schedule: Dictionary = schedule_settings()
	if schedule[SCHEDULE.STARTED]:
		schedule.merge({"phase":"idle","record":{},"hunt_category":0},true)
		_schedule_in_memory(SCHEDULE.ended(schedule))
	reconnect_wait = schedule_enabled()
	if schedule_enabled() and schedule_settings().phase != "idle":
		schedule_machine.paused = true
		schedule_machine.status = "저장된 스케줄 귀환은 AUTO를 다시 켜면 이어집니다"
	if settings().armed:
		paused = true
		status = "저장된 정비는 재시작 후 다시 확인해야 합니다"

func reset_session() -> void:
	_bag_revision=-1
	_stop_walk()
	deadline_ms = 0
	paused = false
	status = ""
	next_automatic_check_ms = 0
	next_schedule_step_ms = 0
	schedule_machine.paused = false
	schedule_machine.status = ""
	schedule_machine.waiting_block = ""
	_time_last_unix = 0
	potion_waived = false
	gem_consent.clear()

func _stop_walk() -> void:
	# Only stop a route that this controller actually started and still owns.
	if walking_target.is_finite() and is_instance_valid(world) and is_instance_valid(world.get("player")):
		var path: PackedVector2Array = world.player.click_path
		if not path.is_empty() and path[path.size()-1].distance_to(walking_target) <= 6.0:
			world.player.clear_click_path()
			world.player.velocity = Vector2.ZERO
	walking_target = Vector2.INF

func _pause(message: String) -> void:
	if paused: return
	paused = true
	status = message
	_stop_walk()
	if world.get("hud") != null: world.hud.show_message(message)

func tick() -> void:
	owner.ask_in_town()
	_time_tick()
	_schedule_tick()
	var local: Dictionary = owner.state.get("maintenance",{})
	if not local.get("armed",false) or paused: return
	if deadline_ms > 0 and Time.get_ticks_msec() > deadline_ms: _pause("시간이 지나 정비를 멈췄습니다")
	elif _now() < int(local.armed_unix): _pause("시계가 뒤로 변경되어 정비를 중지했습니다")

func portals() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world.get("field_map") == null: return result
	for portal: Dictionary in world.field_map.data.get("portal",[]):
		if _portal_contract(portal).get("ok",false): result.append(portal.duplicate(true))
	return result

func _portal_contract(portal: Dictionary) -> Dictionary:
	var field = world.get("field_map")
	if field == null or not bool(field.get_meta("source_map84",false)): return _fail("현재 지도에 검증된 로컬 이동진이 없습니다")
	if portal.has("target_source") or str(portal.get("target_map","")) != str(world.active_map_id): return _fail("이동 좌표가 확인된 같은 맵 이동진만 지원합니다")
	var revision: int = int(field.data.get("layout_revision",0))
	if int(portal.get("target_layout_revision",-1)) != revision: return _fail("이동진의 지도 버전이 다릅니다")
	for key: String in ["position","target_position"]:
		var raw: Variant = portal.get(key)
		if not raw is Array or raw.size() != 2: return _fail("이동진 위치가 확인되지 않았습니다")
		for value: Variant in raw:
			if not (value is int or value is float) or not is_finite(float(value)): return _fail("이동진 좌표가 유효하지 않습니다")
		var point := Vector2(float(raw[0]),float(raw[1]))
		if not field.point_clear(point,4.0): return _fail("이동진 바닥·충돌 확인이 필요합니다")
	var radius: float = float(portal.get("radius",0))
	if not is_finite(radius) or radius <= 0: return _fail("이동진 진입 범위를 확인할 수 없습니다")
	if world.level < int(portal.get("min_level",0)) or (int(portal.get("max_level",0)) > 0 and world.level > int(portal.max_level)): return _fail("이동진 입장 레벨이 맞지 않습니다")
	return {"ok":true,"revision":revision,"position":Vector2(portal.position[0],portal.position[1]),"target":Vector2(portal.target_position[0],portal.target_position[1]),"radius":radius}

func _find_portal(id: String) -> Dictionary:
	if world.get("field_map") == null: return {}
	for portal: Dictionary in world.field_map.data.get("portal",[]):
		if str(portal.get("id","")) == id: return portal
	return {}

func safe_walk(path: PackedVector2Array, target_id: String) -> bool:
	# Reuse the authoritative path, but never walk through another active gate
	# merely because its floor is traversable. Do not invent an alternate route.
	for portal: Dictionary in world.field_map.data.get("portal",[]):
		if str(portal.get("id","")) == target_id: continue
		var raw: Variant = portal.get("position",[])
		if not raw is Array or raw.size() != 2: continue
		var point := Vector2(float(raw[0]),float(raw[1]))
		var radius: float = float(portal.get("radius",0))
		if not point.is_finite() or not is_finite(radius) or radius <= 0: continue
		# SourceField's direct routes contain only the destination, so the first
		# segment must start at the player rather than at path[0].
		var previous: Vector2 = world.player.global_position
		for waypoint: Vector2 in path:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,previous,waypoint)) < radius+4.0: return false
			previous = waypoint
	return true

func preview(do_store: bool, do_sell: bool) -> Dictionary:
	if not do_store and not do_sell: return _fail("보관 또는 판매를 선택해 주세요")
	var base: Dictionary = {}
	var cart: Array = []
	var skipped: Array = []
	var payment: int = 0
	var splits: Array = []
	for mode: String in ["deposit","sell"]:
		if (mode == "deposit" and not do_store) or (mode == "sell" and not do_sell): continue
		var plan: Dictionary = owner.preview(mode,base,{},splits)
		if not plan.get("ok",false): return plan
		base = plan.override
		splits = plan.splits
		cart.append_array(plan.cart)
		skipped.append_array(plan.skipped)
		payment += int(plan.payment)
	return {"ok":true,"cart":cart,"skipped":skipped,"payment":payment,"override":base,"splits":splits,"stamp":owner._stamp("maintenance")}

## "" when arm() can reach this contract-approved portal from the player's
## current position (inside its radius, or an authoritative path that ends at it
## and passes safe_walk); otherwise arm()'s existing refusal reason.
func _walk_problem(portal_id: String, contract: Dictionary) -> String:
	var position: Vector2 = contract.position
	if world.player.global_position.distance_to(position) > float(contract.radius):
		var path: PackedVector2Array = world.find_world_path(world.player.global_position,position)
		if path.is_empty() or path[path.size()-1].distance_to(position) > 6.0: return "현재 위치에서 이동진까지의 경로가 없습니다"
		if not safe_walk(path,portal_id): return "다른 이동진을 지나는 경로입니다. 먼저 가까운 안전 지점으로 이동해주세요"
	return ""

## The player's explicit one-shot portal maintenance (manual; never automatic).
func arm(portal_id: String, do_store: bool, do_sell: bool, timeout_seconds: int, walk: bool = true) -> Dictionary:
	if owner.busy or timeout_seconds < 1 or timeout_seconds > 600: return _fail("정비 설정이 유효하지 않습니다")
	var old: Dictionary = settings()
	var now: int = _now()
	if now < int(old.completed_unix) or now < int(old.armed_unix): return _fail("시계 역행 확인 후 다시 설정해 주세요")
	var portal: Dictionary = _find_portal(portal_id)
	var contract: Dictionary = _portal_contract(portal)
	if not contract.get("ok",false): return contract
	if world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held(): return _fail("이동 불가 상태에서는 정비 이동을 시작할 수 없습니다")
	var position: Vector2 = contract.position
	var walk_problem: String = _walk_problem(portal_id,contract)
	if walk_problem != "": return _fail(walk_problem)
	var plan: Dictionary = preview(do_store,do_sell)
	if not plan.get("ok",false): return plan
	var next: Dictionary = owner.state.duplicate(true)
	var order: Dictionary = old.duplicate(true)
	order.merge({"armed":true,"deposit":do_store,"sell":do_sell,"map_id":str(world.active_map_id),"portal_id":portal_id,"revision":int(contract.revision),"rules_sha":owner.source_rules.fingerprint(),"run_id":int(old.run_id)+1,"completed_run_id":int(old.completed_run_id),"armed_unix":now,"completed_unix":int(old.completed_unix),"timeout_seconds":timeout_seconds},true)
	next["maintenance"] = order
	strip_legacy(next.maintenance)
	var saved: Dictionary = owner.save_settings(next,true)
	if not saved.get("ok",false): return saved
	reset_session()
	reconnect_wait = false
	deadline_ms = Time.get_ticks_msec()+timeout_seconds*1000
	status = "이동진 진입 전 한 번 정비 대기"
	if walk and world.player.global_position.distance_to(position) >= float(contract.radius):
		walking_target = position
		_set_auto(false)
		world._set_click_destination(position)
		if world.player.click_path.is_empty():
			_pause("이동 경로 준비가 중지됐습니다. 다시 확인해 주세요")
			return _fail(status)
	return {"ok":true}

func cancel() -> Dictionary:
	var next: Dictionary = owner.state.duplicate(true)
	var local: Dictionary = settings()
	local["armed"] = false
	next["maintenance"] = local
	return owner.save_settings(next)

func before_portal(portal_id: String) -> Dictionary:
	var local: Dictionary = settings()
	if not local.armed: return {"ok":true,"performed":false}
	if str(world.active_map_id) != str(local.map_id) or portal_id != str(local.portal_id):
		_pause("다른 이동을 선택해 정비를 일시 중지했습니다")
		return {"ok":true,"performed":false}
	tick()
	if paused: return _fail(status)
	if int(local.run_id) <= int(local.completed_run_id) or local.rules_sha != owner.source_rules.fingerprint(): return _fail("정비 설정·규칙이 바뀌었습니다. 다시 확인해 주세요")
	var contract: Dictionary = _portal_contract(_find_portal(portal_id))
	if not contract.get("ok",false) or int(contract.get("revision",-1)) != int(local.revision): return _fail("지도·이동진 버전이 변경되었습니다")
	if world.player.global_position.distance_to(contract.position) >= float(contract.radius): return _fail("이동진에 도착한 뒤 정비할 수 있습니다")
	if world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held(): return _fail("이동 불가 상태에서는 정비할 수 없습니다")
	var plan: Dictionary = preview(bool(local.deposit),bool(local.sell))
	if not plan.get("ok",false):
		_pause(str(plan.get("reason","정비할 수 없습니다")))
		return plan
	if plan.stamp != owner._stamp("maintenance"): return _fail("정비 소지품이 변경되었습니다")
	local["armed"] = false
	local["completed_run_id"] = int(local.run_id)
	local["completed_unix"] = _now()
	strip_legacy(local)
	plan.override[owner.KEY]["maintenance"] = local
	var result: Dictionary = owner.commit_plan(plan)
	if not result.get("ok",false):
		_pause(str(result.get("reason","정비 저장 실패")))
		return result
	reset_session()
	status = "정비 완료 · 이동진 이용"
	return {"ok":true,"performed":true,"resume_auto":false}

## The manual run never resumes AUTO by itself (the automatic policy that did
## is removed).
func after_portal(_result: Dictionary) -> void:
	pass

static func _fail(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}

# --- Original 523 schedule return route (host of schedule_return.gd) -------

func schedule_settings() -> Dictionary:
	var result: Dictionary = SCHEDULE.fresh()
	result.merge(settings().get("schedule",{}),true)
	return result

func schedule_enabled() -> bool:
	return bool(owner.state.get("maintenance",{}).get("schedule",{}).get("enabled",false))

## Whether the schedule route can be enabled now (original tables + level).
func schedule_availability() -> Dictionary:
	return schedule_machine.availability()

func enable_schedule(do_store: bool, do_sell: bool) -> Dictionary:
	if not do_store and not do_sell: return _fail("보관 또는 판매를 선택해 주세요")
	var available: Dictionary = schedule_availability()
	if not available.get("ok",false): return _fail(str(available.get("reason","스케줄 자동 귀환을 사용할 수 없습니다")))
	var next: Dictionary = owner.state.duplicate(true)
	var local: Dictionary = settings()
	var schedule: Dictionary = schedule_settings()
	schedule.merge({"enabled":true,"deposit":do_store,"sell":do_sell,"phase":"idle","record":{},"report":"",SCHEDULE.STARTED:false},true)
	local["schedule"] = schedule
	# One maintenance owner at a time: a pending manual portal run stops.
	local["armed"] = false
	strip_legacy(local)
	next["maintenance"] = local
	var saved: Dictionary = owner.save_settings(next,true)
	if saved.get("ok",false):
		reset_session()
		status = "스케줄 자동 귀환 켜짐 · 인벤토리가 가득 차면 귀환 주문서로 귀환"
	return saved

func disable_schedule() -> Dictionary:
	var next: Dictionary = owner.state.duplicate(true)
	var local: Dictionary = settings()
	var schedule: Dictionary = schedule_settings()
	schedule.merge({"enabled":false,"phase":"idle","record":{},SCHEDULE.STARTED:false},true)
	local["schedule"] = schedule
	next["maintenance"] = local
	var saved: Dictionary = owner.save_settings(next,true)
	if saved.get("ok",false): reset_session()
	return saved

# --- 스케줄 시작 (the original 스케줄 window) ---------------------------------------

## The maintenance settings before the start in progress (null = none held).
var _before_start: Variant = null
## The player confirmed starting with no HP potion (UITextData 43941): there is
## none to run out of until one is owned again.
var potion_waived: bool = false
## The 다이아 the start review showed for the grounds after the first one
## ({schedule ID: price}). Each pays for one move of the started run; it is
## never saved, and a stopped or restarted run has none.
var gem_consent: Dictionary = {}

## An original UITextData_Korean text, on one line.
static func ui_text(id: int, fallback: String) -> String:
	var text: String = str(SCHEDULE.SOURCE.row("UITextData_Korean",id).get("Description","")).strip_edges()
	return fallback if text.is_empty() else " ".join(text.replace("\r","").split("\n",false))

## Why 스케줄 시작 is refused now in category `category` ("" = allowed).
func schedule_start_problem(category: int) -> String:
	var definitions: Dictionary = schedule_definitions()
	if not definitions.get("ok",false): return ""
	if schedule_level() < int(definitions.limit_level): return ui_text(45104,SCHEDULE.unavailable_text(int(definitions.limit_level)))
	var schedule: Dictionary = schedule_settings()
	if SCHEDULE.time_left(schedule,definitions,schedule_day(),category) == 0: return SCHEDULE.schedule_text("SCHEDULE_LIST_HUNT\\PANEL\\ND_TIMEBAR\\LABEL_MESSAGE","이용 시간 만료")
	if int(schedule.save_life_percent) > 0 and SCHEDULE.feature(definitions,"save_life") and schedule_hp_at_or_below(int(schedule.save_life_percent)):
		return ui_text(45074,"자동 귀환 설정된 HP 보다 현재 HP가 부족합니다.")
	# CancelByOverWeight would stop it right after the paid teleport, unless the
	# town step can store or sell something first.
	if schedule_overweight() and not schedule_stock_pending(schedule): return SCHEDULE.report_text(definitions,SCHEDULE.CANCEL_OVER_WEIGHT)+" · "+WEIGHT_PENALTY.unable_text()
	return ""

## 스케줄 시작: the schedule route runs with the saved options from here on.
## `no_potion`: the player confirmed starting without an HP potion. 부족한
## 소모품 구매 먼저 시작 buys before the teleport, as its original text says.
## Without the original tables only the teleport and AUTO run, as before.
func schedule_begin(category: int, no_potion: bool = false) -> Dictionary:
	if not schedule_definitions().get("ok",false): return {"ok":true}
	var problem: String = schedule_start_problem(category)
	if not problem.is_empty(): return _fail(problem)
	_before_start = owner.state.get("maintenance",{}).duplicate(true)
	var schedule: Dictionary = schedule_settings()
	if not schedule.enabled: schedule.merge({"enabled":true,SCHEDULE.STARTED:true},true)
	schedule.merge({"phase":"idle","record":{},"report":"","hunt_category":0},true)
	var local: Dictionary = settings()
	# One maintenance owner at a time: a pending manual portal run stops.
	local["armed"] = false
	owner.state["maintenance"] = local
	reset_session()
	reconnect_wait = false
	potion_waived = no_potion
	_schedule_in_memory(schedule)
	schedule_machine.start_buy(schedule_settings())
	if schedule_machine.paused:
		_before_start = null
		return _fail(schedule_machine.status)
	return {"ok":true}

## The teleport of a begun schedule succeeded and AUTO is on (true), or it did
## not start: the settings are as before.
func schedule_begun(running: bool, gems: Dictionary = {}) -> void:
	gem_consent = gems.duplicate() if running else {}
	if running: schedule_started = true
	elif _before_start is Dictionary:
		owner.state["maintenance"] = _before_start
		if _before_start.is_empty(): owner.state.erase("maintenance")
		potion_waived = false
	_before_start = null

## 스케줄 중지 during a town visit, while AUTO is off.
func schedule_stop() -> void:
	schedule_machine.user_stopped(schedule_settings())

## Assessment refusals that stop the list with their original report; every
## other refusal leaves that ground out (UITextData 45054).
const GROUND_STOPS: Dictionary = {"INSUFFICIENT_ADENA":SCHEDULE.CANCEL_LACK_COST,"INSUFFICIENT_GEM":SCHEDULE.CANCEL_LACK_COST,"GEM_LOCKED":SCHEDULE.CANCEL_LOCK_CURRENCY}
const GROUND_WAITS: Array[String] = ["DEAD","MOVEMENT_STATE","SAVE_GUARD"]

## TWILIGHT engineering bound (not an original value).
const GROUND_SECONDS: int = 60

## The seconds a ground may still be hunted: its category's today and, of a
## 특수 던전, its own.
func _ground_seconds(schedule: Dictionary, definitions: Dictionary, entry: Dictionary, assessed: Dictionary) -> int:
	var left: int = SCHEDULE.time_left(schedule,definitions,schedule_day(),int(entry.category.ID))
	if left < 0: left = GROUND_SECONDS
	if assessed.has("special_dungeon_id"):
		for group: Variant in world.dungeon_play.timed_land(int(entry.destinations[0].land.ID)).get("groups",[]):
			var pool: Dictionary = world.dungeon_play.pool(int(group),_now())
			left = mini(left,int(pool.base)+int(pool.bonus))
	return left

func schedule_list() -> Array:
	var presets: Dictionary = schedule_settings().get("presets",{})
	return [] if presets.is_empty() else presets.lists[int(presets.active)-1]

## The highest-priority ground of the active list that may be hunted now:
## {id, link, category, name}, with `report`/`reason` when its cost stops the
## schedule and `wait` in a passing state; {} when none is left.
## `asking`: for the start review, which shows each 다이아 price first.
func schedule_next_ground(asking: bool = false) -> Dictionary:
	if not world.has_method("auto_hunting_movement_assessment"): return {}
	var definitions: Dictionary = schedule_definitions()
	var schedule: Dictionary = schedule_settings()
	for value: Variant in schedule_list():
		var id: int = int(value)
		world._ensure_hunting_schedule()
		var entry: Dictionary = world.auto_hunting_schedule.destination(id)
		if entry.is_empty() or SCHEDULE.time_left(schedule,definitions,schedule_day(),int(entry.category.ID)) == 0: continue
		var link: int = int(entry.destinations[0].link.ID)
		var assessed: Dictionary = world.auto_hunting_movement_assessment(id,link,int(entry.teleport.get("TeleportCost",0)) if asking else int(gem_consent.get(id,-1)))
		var ground: Dictionary = {"id":id,"link":link,"category":int(entry.category.ID),"name":load("res://scripts/ui/original_ui/source_main_schedule_window.gd").entry_name(entry)}
		var code: String = str(assessed.get("code",""))
		# The run never pays for a ground that closes right after the arrival.
		if assessed.get("ok",false) and not asking and _ground_seconds(schedule,definitions,entry,assessed) < GROUND_SECONDS: continue
		if assessed.get("ok",false): return ground
		if code in GROUND_WAITS: return ground.merged({"wait":true})
		if GROUND_STOPS.has(code): return ground.merged({"report":GROUND_STOPS[code],"reason":str(assessed.get("reason",""))})
	return {}

## The existing paid teleport to a ground of the list, without the player's
## CancelByUserInput.
func schedule_enter_ground(ground: Dictionary) -> Dictionary:
	var before: int = int(world.gold)
	internal_mode_change = true
	var moved: Dictionary = world.auto_hunting_move(int(ground.id),int(ground.link),int(gem_consent.get(int(ground.id),-1)))
	internal_mode_change = false
	if moved.get("ok",false) or moved.get("uncertain",false): gem_consent.erase(int(ground.id))
	if moved.get("ok",false): schedule_report.entered(_now(),str(ground.name),moved,before-int(world.gold))
	return moved

## Whether an HP potion is left. Asked twice a second while AUTO hunts: the
## last one found answers from its count. With none left the owned names are
## compared only after the bag changed, and searched only when they differ. Off with 자동 HP 회복 (no potion is drunk then).
var _potion_key: String = ""
var _potion_names: int = 0
var _potion_level: int = 0
var _potion_revision: int = -1
func schedule_has_potion() -> bool:
	if not world.has_method("hud_potion_candidates") or not bool(world.ui_preferences.get("consumable_auto",{}).get("hp_enabled",true)): return true
	if not _potion_key.is_empty() and int(world.inventory.get(_potion_key,0)) > 0:
		potion_waived = false
		_potion_revision = -1
		return true
	var revision: Variant = world.get("ownership_revision")
	if revision is int and revision == _potion_revision and int(world.level) == _potion_level: return potion_waived
	var owned: Array = []
	for key: Variant in world.inventory:
		if int(world.inventory[key]) > 0: owned.append(key)
	var names: int = owned.hash()
	if names != _potion_names or int(world.level) != _potion_level:
		_potion_names = names
		_potion_level = int(world.level)
		_potion_key = ""
		# A usable one first; one refused only by a passing state still counts.
		var name_value: String = str(world.hud_potion_name())
		if name_value.is_empty():
			for row: Dictionary in world.hud_potion_candidates():
				if world.PATCH523_ITEM_USE.reason(world._patch523_use_record(str(row.name)),world.level,world.BASE508.source_class_id(world.job_class)).is_empty(): name_value = str(row.name); break
		_potion_key = name_value
		if not name_value.is_empty():
			potion_waived = false
			return true
	_potion_revision = int(revision) if revision is int else -1
	return potion_waived

func _schedule_tick() -> void:
	var schedule: Dictionary = owner.state.get("maintenance",{}).get("schedule",{})
	if not schedule.get("enabled",false) or schedule.get("phase","idle") == "idle" or schedule_machine.paused or owner.busy: return
	if Time.get_ticks_msec() < next_schedule_step_ms or _away_unsettled(): return
	# The "dead" phase is the resurrection itself (ReturnByDead).
	if schedule.phase != "dead" and (world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held()): return
	next_schedule_step_ms = Time.get_ticks_msec()+300
	schedule_machine.advance(schedule_settings())

func _away_unsettled() -> bool:
	var offline: Variant = world.get("offline_reward")
	return offline != null and offline.settling()

## The app came back from a time away that was settled (offline_reward523): a
## running schedule stops with its original report, its settings and list kept.
## AUTO without a schedule hunts on.
func schedule_stop_away() -> void:
	var schedule: Dictionary = schedule_settings()
	if not schedule.enabled or reconnect_wait or schedule_machine.paused or (schedule.phase == "idle" and not world.player.auto_enabled): return
	schedule_machine.stopped_away(schedule)

## The next step of the running schedule revives the dead player.
func schedule_will_revive() -> bool:
	var schedule: Dictionary = owner.state.get("maintenance",{}).get("schedule",{})
	return schedule.get("enabled",false) and schedule.get("phase","idle") == "dead" and not schedule_machine.paused

func schedule_definitions() -> Dictionary:
	if schedule_definitions_override is Dictionary: return schedule_definitions_override
	if _schedule_definitions.is_empty():
		var read: Dictionary = SCHEDULE.read_definitions()
		if not read.get("ok",false): return read
		_schedule_definitions = read
	return _schedule_definitions

func schedule_level() -> int:
	return int(world.level)

var _bag_revision: int=-1
var _bag_counts: Vector2i=Vector2i.ZERO
var _bag_slots: int=0

# AUTO polls can reuse the previous observation until the bag changes.
# Checkout and grant validation still read live inventory independently.
func _observe_bag() -> void:
	var revision: Variant=world.get("ownership_revision")
	var counts:=Vector2i(world.inventory.size(),world.item_instances.size())
	if revision is int and revision==_bag_revision and counts==_bag_counts:return
	_bag_revision=int(revision) if revision is int else -1
	_bag_counts=counts
	_bag_slots=_occupied_slots()

const WEIGHT_PENALTY = preload("res://scripts/combat/weight_penalty523.gd")

## CancelByOverWeight ("행동 불가"): above the 83% limit the character can
## neither attack nor cast. `hunting` first gives AUTO the moment it takes to
## cast an ended 디크리즈 웨이트 again.
func schedule_overweight(hunting: bool = false) -> bool:
	if world.has_method("over_attack_weight"): return world.auto_over_weight() if hunting else world.over_attack_weight()
	return WEIGHT_PENALTY.above(world._inventory_total_weight(),world._carrying_capacity())

## A running schedule answers the weight itself on its next check.
func schedule_handles_weight() -> bool:
	return schedule_enabled() and not schedule_machine.paused and not reconnect_wait

## What the town step stores and sells. The way back to a tower floor stays, and
## so does the registered 자동 구매 count: stored or sold, the same visit bought
## all of it again, every time.
func _stock_plan(schedule: Dictionary, record: Dictionary, do_store: bool, do_sell: bool) -> Dictionary:
	owner.held_names = TOWER_RETURN.held(world,record)
	if schedule.get("buy",false) and SCHEDULE.feature(schedule_definitions(),"buy"):
		for entry: Dictionary in schedule.get("buy_list",[]): owner.held_counts[str(entry.key)] = int(entry.count)
	var plan: Dictionary = preview(do_store,do_sell)
	owner.held_names.clear()
	owner.held_counts.clear()
	return plan

## Whether the town step would store or sell anything now.
func schedule_stock_pending(schedule: Dictionary) -> bool:
	if not (schedule.get("deposit",false) or schedule.get("sell",false)): return false
	var plan: Dictionary = _stock_plan(schedule,schedule_record_position(),bool(schedule.deposit),bool(schedule.sell))
	return plan.get("ok",false) and not plan.cart.is_empty()

## Occupied bag slots as the existing inventory readout counts them: one per
## stack name, one per physical item of a name with physical items. TWILIGHT
## approximation: reward rows the readout groups are counted one per item.
func schedule_occupied_slots(live: bool=false) -> int:
	if live or not world.has_method("_inventory_weight_units"):return _occupied_slots()
	_observe_bag()
	return _bag_slots

func _occupied_slots() -> int:
	var physical: Dictionary = {}
	for id: Variant in world.item_instances:
		var entry: Variant = world.item_instances[id]
		if entry is Dictionary: physical[str(entry.get("name",""))] = int(physical.get(str(entry.get("name","")),0))+1
	var used: int = 0
	for name: Variant in world.inventory:
		if int(world.inventory[name]) <= 0 or str(name) in WALLET_ONLY: continue
		used += maxi(1,int(physical.get(str(name),0)))
	return used

## The exact original Normal stack of the return scroll `id`, or "".
func schedule_scroll_key(id: int) -> String:
	if not REGIONAL_RETURN.DATA.data.get("items",{}).has(str(id)): return ""
	var key: String = REGIONAL_RETURN.native_key(id)
	if int(world.inventory.get(key,0)) < 1 or world._item_locked(key,""): return ""
	var identity: Dictionary = REGIONAL_RETURN.stack_identity(key,world._find_catalog_item_record(key))
	return key if int(identity.get("item_class_id",0)) == id else ""

## The transient movement state that refuses the return scroll now ("" =
## none); the schedule waits on it (world.auto_schedule_return_block).
func schedule_return_block() -> String:
	return str(world.auto_schedule_return_block()) if world.has_method("auto_schedule_return_block") else ""

func schedule_record_position() -> Dictionary:
	return world.auto_schedule_position() if world.has_method("auto_schedule_position") else {}

## The existing return-scroll owner (consumable_service, original 239 rule,
## current523_return_destination): debit, move and save in one transaction.
func schedule_use_return_scroll(key: String) -> Dictionary:
	var ready: Dictionary = _plain_scroll(key)
	if not ready.get("ok",false): return ready
	internal_mode_change = true
	var result: Dictionary = world.consumable_service.use_owned_native_return(key)
	internal_mode_change = false
	if result.get("ok",false) and world.get("hud") != null: world.hud.append_log(str(result.get("message","")))
	return result

## The scroll's owner spends units counted under the name only. With none left
## but bought ones (stacks with a receipt) the save refused the return and the
## run stopped; they are handed over first, as a tap on the scroll does.
func _plain_scroll(key: String) -> Dictionary:
	if world._item_locked(key,""): return {"ok":true} # Its owner refuses it.
	var stacks: Script = load("res://scripts/loot/current523_native_stack.gd")
	var ids: Array[String] = []
	for uid: String in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary and entry.get("name") == key and entry.has(stacks.RECEIPT): ids.append(uid)
	if ids.is_empty() or int(stacks.warehouse_legacy_quantity(world,key,int(world.inventory.get(key,0)),world.item_instances,ids,false)) > 0: return {"ok":true}
	return stacks.handoff_plain(world,key)

## The existing registered-target transaction (preview + commit_plan, the
## same code the portal route ran on arrival). It needs no NPC position.
func schedule_stock(do_store: bool, do_sell: bool, next_schedule: Dictionary) -> Dictionary:
	var local: Dictionary = settings()
	local["schedule"] = next_schedule
	var plan: Dictionary = _stock_plan(next_schedule,next_schedule.get("record",{}),do_store,do_sell) if do_store or do_sell else {"ok":true,"cart":[]}
	if not plan.get("ok",false): return plan
	if plan.cart.is_empty():
		var next: Dictionary = owner.state.duplicate(true)
		next["maintenance"] = local
		var saved: Dictionary = owner.save_settings(next,true)
		return {"ok":saved.get("ok",false),"reason":str(saved.get("reason","")),"deposit":[],"sell":[],"payment":0}
	plan.override[owner.KEY]["maintenance"] = local
	var result: Dictionary = owner.commit_plan(plan)
	if not result.get("ok",false): return result
	var deposited: Array = []
	var sold: Array = []
	for entry: Dictionary in result.cart: (deposited if entry.mode == "deposit" else sold).append({"name":entry.name,"id":entry.id,"quantity":int(entry.quantity),"payment":int(entry.payment)})
	return {"ok":true,"deposit":deposited,"sell":sold,"payment":int(plan.payment)}

## A tower floor takes its scroll (tower_schedule_return523).
const TOWER_RETURN = preload("res://scripts/warehouse/tower_schedule_return523.gd")
func schedule_reenter(record: Dictionary) -> Dictionary:
	internal_mode_change = true
	var result: Dictionary
	if TOWER_RETURN.applies(world,record): result = TOWER_RETURN.reenter(world,record)
	else: result = world.auto_schedule_reenter(record) if world.has_method("auto_schedule_reenter") else _fail("재입장 이동을 사용할 수 없습니다")
	internal_mode_change = false
	if result.has("item"): schedule_message("%s 1장을 쓰고 사냥터로 돌아갔습니다" % str(result.item))
	return result

func schedule_edit_locked() -> bool:
	if schedule_machine.paused: return false
	var schedule: Dictionary = owner.state.get("maintenance",{}).get("schedule",{})
	if (schedule_started or schedule.get(SCHEDULE.STARTED,false)) and world.player.auto_enabled: return true
	return schedule.get("enabled",false) and schedule.get("phase","idle") != "idle"

func schedule_save(next: Dictionary) -> bool:
	var state: Dictionary = owner.state.duplicate(true)
	var local: Dictionary = settings()
	local["schedule"] = next
	state["maintenance"] = local
	return owner.save_settings(state,true).get("ok",false)

func schedule_set_auto(enabled: bool) -> void:
	# A terminal cancellation/expiry toggles AUTO internally, bypassing
	# mode_changed. Do not leave the next ordinary AUTO session locked.
	if not enabled: schedule_started = false
	if enabled and (world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held()): return
	if world.player.auto_enabled != enabled: _set_auto(enabled)

func schedule_message(text: String) -> void:
	if text.is_empty(): return
	if world.get("hud") != null:
		world.hud.show_message(text)
		world.hud.append_log("스케줄 · "+text)

func schedule_report_place() -> String:
	if world.field_map == null: return ""
	var region: Dictionary = world.field_map.region_at(world.player.global_position)
	# Native fields can name an original UIMapArea outside a safe village.
	# Don't display the fallback technical region as a guessed town.
	if region.get("native_m_rules_verified",false) or str(region.get("id","")).contains(":area:"):
		return str(region.get("name",""))
	return ""

func schedule_report_arrived(departure: String, ground: String, moved: Dictionary, debit: int) -> void:
	schedule_report.arrived(_now(),departure,ground,moved,debit)

func schedule_step(name: String, detail: Dictionary) -> void:
	if schedule_report.active and name != "wait":
		var place := schedule_report_place() if name in ["time_expired_end","restore_exp","restore_item","deposit","sell"] else ""
		schedule_report.step(_now(),name,detail,place)
	if schedule_step_listener.is_valid(): schedule_step_listener.call(name,detail)

# --- Phase (a)-2 options and hosts --------------------------------------------

## Saves the phase (a)-2 options (keys of SCHEDULE.OPTION_DEFAULTS except the
## buy list, which has its own registration below). Refused while a run is
## in progress so a saved run never changes under it.
func schedule_set_options(options: Dictionary) -> Dictionary:
	var schedule: Dictionary = schedule_settings()
	if schedule.phase != "idle": return _fail("스케줄 진행 중에는 옵션을 바꿀 수 없습니다")
	for key: String in options:
		if key == "buy_list" or not SCHEDULE.OPTION_DEFAULTS.has(key): return _fail("알 수 없는 스케줄 옵션")
		schedule[key] = options[key]
	if not SCHEDULE.valid(schedule): return _fail("스케줄 옵션 값이 유효하지 않습니다")
	return {"ok":schedule_save(schedule),"reason":"설정 저장 실패 · 이전 설정 보존"}

## Town steps 2/3 of the schedule (자동 보관 / 자동 판매: schedule deposit /
## sell), set alone (the original 옵션 tab's PANEL_STORAGE / PANEL_SELL).
## Refused while a run is in progress, and while the schedule is on with both
## off (enable_schedule's own rule; the window's start needs neither).
func schedule_set_stock(do_store: bool, do_sell: bool) -> Dictionary:
	var schedule: Dictionary = schedule_settings()
	if schedule.phase != "idle": return _fail("스케줄 진행 중에는 옵션을 바꿀 수 없습니다")
	if schedule.enabled and not schedule[SCHEDULE.STARTED] and not do_store and not do_sell: return _fail("보관 또는 판매를 선택해 주세요")
	schedule["deposit"] = do_store
	schedule["sell"] = do_sell
	if not SCHEDULE.valid(schedule): return _fail("스케줄 옵션 값이 유효하지 않습니다")
	return {"ok":schedule_save(schedule),"reason":"설정 저장 실패 · 이전 설정 보존"}

## Registered 통합 창고 auto-deposit / 아이템 매입 auto-sell targets (the
## original 옵션 tab's PANEL_STORAGE / PANEL_SELL are usable only with some).
func schedule_stock_targets() -> Dictionary:
	return {"deposit":(owner.state.get("deposit",[]) as Array).size(),"sell":(owner.state.get("sell",[]) as Array).size()}

## The general-store goods (자동 구매 - 잡화상) an item can be bought from:
## the existing NPC merchant offers (MerchantGoods, sale action) of a merchant
## the shop runtime classifies as a 잡화상인, lowest offer ID that the existing
## quote accepts now. TWILIGHT 근사: no NPC walk (the town steps already run
## without NPC positions), and the first quoting offer is used.
func _general_offers(item_filter: int=0) -> Dictionary:
	var shop = world.get("source_shop")
	var grouped: Dictionary={}
	if shop == null or shop.get("catalog") == null or not shop.catalog.available():return grouped
	var general: Dictionary={}
	for row: Dictionary in shop.catalog.rows("MerchantGoods"):
		var item: int=int(row.get("ItemClassID",0))
		if (item_filter>0 and item!=item_filter) or int(row.get("DialogActionTypeID",0))!=1:continue
		var merchant: int=int(row.get("MerchantsID",0))
		if not general.has(merchant):general[merchant]=shop.general_store_merchant(merchant)
		if not general[merchant]:continue
		if not grouped.has(item):grouped[item]=[]
		grouped[item].append(int(row.ID))
	return grouped

func _preferred_offer(ids: Array) -> Dictionary:
	var shop = world.get("source_shop")
	ids.sort()
	var last: String = "잡화상인이 파는 원본 상품이 아닙니다"
	for id: int in ids:
		var quoted: Dictionary = shop.quote_merchant(id,1)
		if quoted.get("ok",false):
			return {"ok":true,"offer_id":id,"key":str(quoted.name),"bundle":int(quoted.goods[0].amount)}
		last = str(quoted.get("reason",last))
	return _fail(last)

func schedule_buy_offer(item_class_id: int) -> Dictionary:
	return _preferred_offer(_general_offers(item_class_id).get(item_class_id,[]))

## Group once when opening registration. AUTO only looks up saved offer IDs.
func schedule_buy_candidates() -> Array:
	var result: Array = []
	var grouped: Dictionary=_general_offers()
	for item: int in grouped:
		var offer: Dictionary=_preferred_offer(grouped[item])
		if offer.ok:result.append({"item_class_id":item,"offer_id":int(offer.offer_id),"key":str(offer.key),"bundle":int(offer.bundle)})
	return result

## Registers (or updates) the auto-buy count of an item; at most the original
## AutoBuyMaxCount registrations.
func schedule_register_buy(item_class_id: int, count: int, selected: Dictionary={}) -> Dictionary:
	var definitions: Dictionary = schedule_definitions()
	if not SCHEDULE.feature(definitions,"buy"): return _fail("원본 자동 구매 자료 없음")
	var schedule: Dictionary = schedule_settings()
	if schedule.phase != "idle": return _fail("스케줄 진행 중에는 등록을 바꿀 수 없습니다")
	if count < 1: return _fail("구매 개수는 1 이상이어야 합니다")
	var offer: Dictionary
	if selected.is_empty():
		offer=schedule_buy_offer(item_class_id)
	else:
		if int(selected.get("item_class_id",0))!=item_class_id:return _fail("등록 상품 불일치")
		offer=_registered_offer(selected)
		if offer.ok and int(offer.bundle)!=int(selected.get("bundle",0)):return _fail("상품 수량 변경 · 목록을 다시 열어주세요")
	if not offer.ok: return offer
	var list: Array = schedule.buy_list.duplicate(true)
	var entry: Dictionary = {"item_class_id":item_class_id,"offer_id":int(offer.offer_id),"key":str(offer.key),"count":count}
	var replaced: bool = false
	for index: int in range(list.size()):
		if int(list[index].item_class_id) == item_class_id: list[index] = entry; replaced = true
	if not replaced:
		if list.size() >= int(definitions.auto_buy_max): return _fail("자동 구매 등록은 %d개까지입니다" % int(definitions.auto_buy_max))
		list.append(entry)
	schedule["buy_list"] = list
	if not SCHEDULE.valid(schedule): return _fail("자동 구매 등록 값이 유효하지 않습니다")
	return {"ok":schedule_save(schedule),"reason":"설정 저장 실패 · 이전 설정 보존","entry":entry}

func schedule_unregister_buy(item_class_id: int) -> Dictionary:
	var schedule: Dictionary = schedule_settings()
	if schedule.phase != "idle": return _fail("스케줄 진행 중에는 등록을 바꿀 수 없습니다")
	schedule["buy_list"] = schedule.buy_list.filter(func(entry: Dictionary) -> bool: return int(entry.item_class_id) != item_class_id)
	return {"ok":schedule_save(schedule),"reason":"설정 저장 실패 · 이전 설정 보존"}

func schedule_owned(key: String) -> int:
	return int(world.inventory.get(key,0))

func _registered_offer(entry: Dictionary) -> Dictionary:
	var shop = world.get("source_shop")
	if shop == null:return _fail("원본 상점 자료 없음")
	var id: int=int(entry.offer_id)
	var quoted: Dictionary=shop.quote_merchant(id,1)
	if not quoted.get("ok",false):
		var reason: String=str(quoted.get("reason",""))
		return {"ok":false,"reason":reason,"lack_cost":reason==SHOP_LACK_COST}
	var row: Dictionary=quoted.get("source_reference",{}).get("goods",{})
	if int(row.get("ID",0))!=id or int(row.get("ItemClassID",0))!=int(entry.item_class_id) or int(row.get("DialogActionTypeID",0))!=1 or not shop.general_store_merchant(int(row.get("MerchantsID",0))) or str(quoted.name)!=str(entry.key):
		return _fail("등록한 상품이 바뀌었습니다. 다시 등록해 주세요")
	var bundle: int=int(quoted.goods[0].amount)
	if bundle<1:return _fail("묶음 수량 오류")
	return {"ok":true,"key":str(quoted.name),"offer_id":id,"bundle":bundle}

static func lots_for_target(missing: int,bundle: int) -> int:
	if bundle<1 or missing<1:return 0
	@warning_ignore("integer_division")
	return 1+(missing-1)/bundle

## The existing NPC merchant purchase (bag delivery, one save) of `quantity`
## of a registered entry. The offer must still sell the registered stack.
func schedule_buy(entry: Dictionary, quantity: int) -> Dictionary:
	var shop = world.get("source_shop")
	if shop == null: return _fail("원본 상점 자료 없음")
	if internal_mode_change:return _fail("구매 진행 중")
	var missing: int=mini(quantity,int(entry.count)-schedule_owned(str(entry.key)))
	if missing<=0:return {"ok":true,"quantity":0}
	var offer: Dictionary=_registered_offer(entry)
	if not offer.ok:return offer
	var id: int=offer.offer_id
	var bundle: int=offer.bundle
	var lots: int=lots_for_target(missing,bundle)
	# Requote and validate payment, weight and space atomically in buy_merchant.
	internal_mode_change = true
	var bought: Dictionary = shop.buy_merchant(id,lots,SHOP.Delivery.BAG)
	internal_mode_change = false
	if not bought.get("ok",false):
		var reason: String=str(bought.get("reason","구매 실패"))
		return {"ok":false,"reason":reason,"lack_cost":reason==SHOP_LACK_COST}
	if schedule_report.active and bought.get("delivered",false):
		var order: Dictionary = shop.state.orders.get(str(bought.get("order_id","")),{})
		schedule_report.purchase(_now(),schedule_report_place(),order,id)
	if world.get("hud") != null: world.hud.append_log(str(bought.get("reason","")))
	# The store window's publish: fold the bought units onto their stack. Left
	# apart, the next AUTO check counts them as a slot and goes home "full".
	if bought.get("delivered",false) and world.has_method("publish_bag_change_hud"): world.publish_bag_change_hud("schedule_buy")
	return {"ok":true,"quantity":lots*bundle,"lots":lots}

func schedule_hp_at_or_below(percent: int) -> bool:
	if not is_instance_valid(world): return false
	var maximum: int = int(world._effective_max_hp())
	return maximum > 0 and int(world.hp) > 0 and int(world.hp)*100 <= maximum*percent

func schedule_free_restore_remaining() -> int:
	if not is_instance_valid(world) or world.get("death_recovery") == null: return 0
	return int(world.death_recovery.free_remaining())

func schedule_death_saved() -> bool:
	if not is_instance_valid(world) or world.get("death_recovery") == null: return false
	return world.death_recovery.pending.is_empty() and not str(world.death_recovery.state.dead_id).is_empty()

## The existing death recovery's resurrection (restart village on a 523 field).
func schedule_resurrect() -> Dictionary:
	# Already revived through the death screen (e.g. after a reload): go on.
	if str(world.death_recovery.state.dead_id).is_empty() and world.death_recovery.pending.is_empty() and int(world.hp) > 0: return {"ok":true,"already":true}
	internal_mode_change = true
	var result: Dictionary = world.death_recovery.resurrect()
	internal_mode_change = false
	return result

## Town step 1 자동 복구 through the existing death recovery: EXP with the free
## restore count (AutoRestoreExp), items with adena ("아이템 복구에는 아데나를
## 사용", AutoRestoreItem). 미해석: a paid EXP restore after the free count and
## AutoEquipItem (TWILIGHT death losses never take a worn item).
func schedule_restore() -> Dictionary:
	var death = world.death_recovery
	var result: Dictionary = {"exp":[],"item":[],"exp_skipped":[],"item_skipped":[]}
	for kind: String in ["exp","item"]:
		for id: String in death.active_losses(kind):
			var mode: String = "free" if kind == "exp" else "adena"
			var quoted: Dictionary = death.quote(id,kind,mode)
			if not quoted.get("ok",false):
				result[kind+"_skipped"].append({"id":id,"reason":str(quoted.get("message",""))})
				continue
			var done: Dictionary = death.recover({"id":id,"kind":kind,"mode":mode,"revision":quoted.revision,"cost":quoted.cost,"certificate":quoted.certificate})
			if done.get("ok",false): result[kind].append({"id":id,"mode":mode,"cost":int(quoted.cost)})
			else: result[kind+"_skipped"].append({"id":id,"reason":str(done.get("message",""))})
	return result

## Called by the world right after the existing death runtime handled a death.
func schedule_after_death(was_auto: bool, record: Dictionary) -> void:
	schedule_machine.on_death(schedule_settings(),was_auto,record)

## The hours of the 특수 던전 Land a schedule hunts in are spent and the player
## is about to be sent home, which turns AUTO off: where it hunted, or {} when
## no schedule is hunting. schedule_land_closed() must follow.
func schedule_land_closing() -> Dictionary:
	var schedule: Dictionary = schedule_settings()
	if schedule_machine.paused or not schedule.enabled or schedule.phase != "idle" or int(schedule.hunt_category) <= 0 or not world.player.auto_enabled: return {}
	var record: Dictionary = schedule_record_position()
	if not record.is_empty(): internal_mode_change = true
	return record

func schedule_land_closed(record: Dictionary) -> void:
	internal_mode_change = false
	schedule_machine.land_closed(schedule_settings(),record)

# --- Phase (a)-3: hunting time per AutoScheduleCategory (ReturnByTimeExpired)

## TWILIGHT engineering bound (not an original value): a gap between two
## hunting ticks longer than this (the app suspended, a long load) is not
## counted as hunting time.
const TIME_GAP_SECONDS: int = 10
var _time_last_unix: int = 0

## The game-calendar day of the existing clock (_now, test_unix_time): 05:00
## Korea time, the boundary every daily reset uses (quest_service).
func schedule_day() -> int:
	return QUEST_CALENDAR.korean_daily_key(_now())

## Seconds left today in the running schedule's category (-1: no limit).
func schedule_time_left(definitions: Dictionary) -> int:
	return SCHEDULE.time_left(schedule_settings(),definitions,schedule_day())

## The per-category hunting time today, for readouts and pack evidence.
func schedule_time_status() -> Dictionary:
	var definitions: Dictionary = schedule_definitions()
	var schedule: Dictionary = schedule_settings()
	var day: int = schedule_day()
	var time: Dictionary = definitions.get("time",{})
	var categories: Array = []
	for id: Variant in time.get("categories",{}):
		categories.append({"id":int(id),"limit_seconds":SCHEDULE.category_limit(definitions,int(id)),"used_seconds":SCHEDULE.time_used(schedule,int(id),day),"left_seconds":SCHEDULE.time_left(schedule,definitions,day,int(id))})
	return {"available":SCHEDULE.feature(definitions,"time"),"reason":str(time.get("reason","")),"unit":str(time.get("unit","")),"day":day,"hunt_category":int(schedule.hunt_category),"categories":categories}

## Whether a schedule may start in category `id` (스케줄 시작): refused only
## while the schedule route is on and that category has no time left today.
func schedule_category_start(id: int) -> Dictionary:
	if not schedule_enabled(): return {"ok":true}
	var definitions: Dictionary = schedule_definitions()
	if SCHEDULE.time_left(schedule_settings(),definitions,schedule_day(),id) != 0: return {"ok":true}
	return {"ok":false,"reason":SCHEDULE.report_text(definitions,SCHEDULE.RETURN_TIME_EXPIRED)}

## A schedule started in category `id` (the world's 스케줄 시작 move): that
## category's time counts from now. Kept in the held settings and written by
## the next save (the move itself was already saved).
func schedule_hunt_started(id: int) -> void:
	if not schedule_enabled() or id <= 0: return
	var schedule: Dictionary = schedule_settings()
	if schedule.phase != "idle": return
	schedule["hunt_category"] = id
	_time_last_unix = 0
	_schedule_in_memory(schedule)

## Hunting time: while the schedule route is on, idle (hunting), its
## category set, AUTO on and the player alive, each whole second of the
## existing clock counts for that category. A clock moved backwards adds
## nothing and never resets the day.
func _time_tick() -> void:
	var schedule: Dictionary = owner.state.get("maintenance",{}).get("schedule",{})
	var category: int = int(schedule.get("hunt_category",0))
	var counting: bool = bool(schedule.get("enabled",false)) and schedule.get("phase","idle") == "idle" and category > 0 and not schedule_machine.paused \
		and owner != null and not owner.busy and is_instance_valid(world) and is_instance_valid(world.get("player")) and bool(world.player.auto_enabled) and int(world.hp) > 0
	if not counting:
		_time_last_unix = 0
		return
	var now: int = _now()
	if _time_last_unix <= 0 or now < _time_last_unix:
		_time_last_unix = now
		return
	var elapsed: int = now-_time_last_unix
	if elapsed < 1: return
	_time_last_unix = now
	if elapsed > TIME_GAP_SECONDS: return
	_schedule_in_memory(SCHEDULE.add_time(schedule_settings(),category,schedule_day(),elapsed))

## Writes the schedule state into the held settings without a save of its
## own; every later game save (world save, schedule_save) carries it.
func _schedule_in_memory(next: Dictionary) -> void:
	if not owner.state.get("maintenance") is Dictionary or not SCHEDULE.valid(next): return
	owner.state.maintenance["schedule"] = next
