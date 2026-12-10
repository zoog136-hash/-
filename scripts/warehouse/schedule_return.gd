extends RefCounted
## Original 523 스케줄(AutoSchedule) return route for automatic maintenance,
## phase (a)-1: return → 자동 보관 → 자동 판매 → 사냥터 재입장.
##
## Original basis (read at runtime from the original definition tables; no
## original value or string is committed here):
## - ConstantData PowerSavingModeReturnScrollItemClassID: the return scroll an
##   automatic town return uses (UI: the return scroll is used automatically).
## - ConstantData ServerAutoScheduleLimitLevel: below it the schedule route is
##   unavailable.
## - ConstantData MaxExtendableInventorySlotCount: the bag size the existing
##   inventory readout uses (lineage_inventory_ui._slot_capacity).
## - AutoScheduleReportType rows (ID, Name, Desc, Message): the report texts
##   of ReturnByFullInventory and the CancelBy* stops.
## The original town order is 자동 복구 → 자동 보관 → 자동 판매 → 자동 구매(마법
## 주문서 상인) → 자동 구매(잡화상) → 재입장, only checked options run.
## TODO (a)-2: 자동 복구 (before deposit), 자동 구매 x2 (after sale),
## ReturnBySaveLife (HP below the set value, return-only item),
## ReturnByLackItems (a bought item count reaches 0), ReturnByTimeExpired,
## ReturnByDead and ScheduleAutoReturnItem / ScheduleReturnItemCostlimit.
## They are read for evidence only and run nothing in this phase.
##
## The machine is host driven: every world effect goes through `host`
## (inventory_maintenance.gd in the game, a fixture in tests), so the steps
## below are the whole policy.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const MODE: String = "original_auto_schedule_return_v1"
## [ConstantData ID, expected original Name]. Values are read at runtime.
const RETURN_SCROLL: Array = [51612,"PowerSavingModeReturnScrollItemClassID"]
const LIMIT_LEVEL: Array = [53004,"ServerAutoScheduleLimitLevel"]
const SLOT_CAPACITY: Array = [851,"MaxExtendableInventorySlotCount"]
const AUTO_RETURN_ITEM: Array = [52424,"ScheduleAutoReturnItem"]
const RETURN_ITEM_COST_LIMIT: Array = [52434,"ScheduleReturnItemCostlimit"]
const REPORT_TABLE: String = "AutoScheduleReportType"
## Report types this phase uses (by original Name).
const RETURN_FULL: String = "ReturnByFullInventory"
const CANCEL_LACK_COST: String = "CancelByLackCost"
const CANCEL_OVER_WEIGHT: String = "CancelByOverWeight"
const CANCEL_NPC_SHOP: String = "CancelByNpcShop"
const CANCEL_USER_INPUT: String = "CancelByUserInput"
const REPORTS: Array[String] = [RETURN_FULL,CANCEL_LACK_COST,CANCEL_OVER_WEIGHT,CANCEL_NPC_SHOP,CANCEL_USER_INPUT]
## idle: hunting. returned: the return scroll was requested (town steps
## next). stocked: deposit/sale committed (re-entry next).
const PHASES: Array[String] = ["idle","returned","stocked"]
## Travel locks the schedule return waits out instead of cancelling.
const RETRY_BLOCKS: Array[String] = ["portal_cooldown","movement_locked"]

## The host (inventory_maintenance) owns this machine, so the back
## reference is weak: a strong one is a RefCounted cycle that leaks both
## scripts at exit ("2 resources still in use").
var _host_ref: WeakRef = null
var host: Object:
	get: return _host_ref.get_ref() if _host_ref != null else null
	set(value): _host_ref = weakref(value) if value != null else null
var paused: bool = false
var status: String = ""
var last_step: String = ""
## The movement state the return is waiting on ("" = not waiting).
var waiting_block: String = ""

func configure(value: Object) -> void:
	host = value

static func fresh() -> Dictionary:
	return {"mode":MODE,"enabled":false,"deposit":true,"sell":true,"phase":"idle","run_id":0,"completed_run_id":0,"report":"","record":{}}

static func _whole(value: Variant, low: float = 0.0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= low and float(value) <= 9007199254740991.0

static func valid(raw: Variant) -> bool:
	if not raw is Dictionary: return false
	if raw.is_empty(): return true
	if raw.get("mode") != MODE: return false
	for key: String in ["enabled","deposit","sell"]:
		if not raw.get(key) is bool: return false
	if not raw.get("phase") in PHASES or not raw.get("report") is String: return false
	if not _whole(raw.get("run_id")) or not _whole(raw.get("completed_run_id")) or raw.completed_run_id > raw.run_id: return false
	return valid_record(raw.get("record"), raw.phase != "idle")

static func valid_record(raw: Variant, required: bool) -> bool:
	if not raw is Dictionary: return false
	if raw.is_empty(): return not required
	if raw.get("kind") == "source":
		var cell: Variant = raw.get("cell")
		return _whole(raw.get("land_id")) and cell is Array and cell.size() == 2 and _whole(cell[0]) and _whole(cell[1])
	if raw.get("kind") == "map":
		var point: Variant = raw.get("position")
		if not raw.get("map_id") is String or str(raw.map_id).is_empty() or not point is Array or point.size() != 2: return false
		for value: Variant in point:
			if not (value is int or value is float) or not is_finite(float(value)): return false
		return true
	return false

## {ok, value, name} for one pinned ConstantData row (Name must match).
static func constant(pin: Array) -> Dictionary:
	if SOURCE.not_installed(): return {"ok":false,"id":pin[0],"reason":"원본 정의 미설치"}
	var row: Dictionary = SOURCE.row("ConstantData", int(pin[0]))
	var value: String = str(row.get("Value","")).strip_edges()
	if row.is_empty() or str(row.get("Name","")) != str(pin[1]) or not value.is_valid_int():
		return {"ok":false,"id":pin[0],"reason":"원본 상수 없음: ConstantData#%d" % int(pin[0])}
	return {"ok":true,"id":pin[0],"name":str(row.Name),"value":int(value)}

## Report text columns in preference order: Message, else Desc. In the
## original table they hold DescData IDs (integers), resolved through
## DescData_Korean like every other original text.
const REPORT_TEXT_FIELDS: Array = [["Message","MessageID","MessageDescID"],["Desc","DescID"]]
const DESC_TABLE: String = "DescData_Korean"

## The original report rows by Name: {Name: {id, name, text, source}}.
static func report_rows() -> Dictionary:
	if SOURCE.not_installed(): return {}
	var describe: Callable = func(id: int) -> String: return str(SOURCE.row(DESC_TABLE,id).get("Description","")).strip_edges()
	return report_rows_from(SOURCE.rows(REPORT_TABLE),describe)

static func _desc_id(value: Variant) -> int:
	if value is int: return value
	if value is float and is_finite(value) and value == floorf(value): return int(value)
	if value is String and str(value).strip_edges().is_valid_int(): return int(str(value).strip_edges())
	return 0

## The text is the row's Message, else its Desc: a DescData ID resolved with
## `describe` (id → Korean text, "" when missing), or literal non-numeric text.
## Only when neither resolves is the row Name used. `source` names the column
## (and DescData ID) the text came from; one SCHEDULE_REPORT_TEXT line each.
static func report_rows_from(rows: Array, describe: Callable) -> Dictionary:
	var result: Dictionary = {}
	for row: Variant in rows:
		if not row is Dictionary: continue
		var name: String = str(row.get("Name",""))
		if not name in REPORTS: continue
		var text: String = ""
		var source: String = ""
		for group: Array in REPORT_TEXT_FIELDS:
			for field: String in group:
				if not row.has(field) or row[field] == null: continue
				var id: int = _desc_id(row[field])
				if id > 0:
					var described: String = str(describe.call(id)).strip_edges()
					if not described.is_empty(): text = described; source = "%s→%s#%d" % [field,DESC_TABLE,id]
				elif not row[field] is int and not row[field] is float:
					var literal: String = str(row[field]).strip_edges()
					if not literal.is_empty() and not literal.is_valid_float() and literal != "<null>": text = literal; source = field
				if not text.is_empty(): break
			if not text.is_empty(): break
		if text.is_empty(): text = name; source = "Name"
		result[name] = {"id":int(row.get("ID",0)),"name":name,"text":text,"source":source}
		print("SCHEDULE_REPORT_TEXT ",JSON.stringify({"name":name,"source":source,"text":text}))
	return result

## Everything this phase needs from the original tables, or ok=false with the
## first missing input (the route is then unavailable; nothing is guessed).
static func read_definitions() -> Dictionary:
	var scroll: Dictionary = constant(RETURN_SCROLL)
	var limit: Dictionary = constant(LIMIT_LEVEL)
	var slots: Dictionary = constant(SLOT_CAPACITY)
	for value: Dictionary in [scroll,limit,slots]:
		if not value.ok: return {"ok":false,"reason":str(value.reason)}
	var reports: Dictionary = report_rows()
	for name: String in REPORTS:
		if not reports.has(name): return {"ok":false,"reason":"원본 스케줄 보고 유형 없음: "+name}
	if scroll.value <= 0 or limit.value < 0 or slots.value <= 0: return {"ok":false,"reason":"원본 스케줄 상수 값 확인 필요"}
	return {"ok":true,"scroll_id":int(scroll.value),"limit_level":int(limit.value),"slot_capacity":int(slots.value),"reports":reports,
		# Phase (a)-2 inputs, evidence only.
		"auto_return_item":constant(AUTO_RETURN_ITEM),"return_item_cost_limit":constant(RETURN_ITEM_COST_LIMIT)}

static func report_text(definitions: Dictionary, name: String) -> String:
	return str(definitions.get("reports",{}).get(name,{}).get("text",name))

static func unavailable_text(limit_level: int) -> String:
	# TWILIGHT wording; the original limit value itself is read at runtime.
	return "스케줄 자동 귀환은 %d레벨부터 이용할 수 있습니다" % limit_level

## Whether enabling is allowed now: original tables present and level >= limit.
func availability() -> Dictionary:
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false): return {"ok":false,"reason":str(definitions.get("reason","원본 스케줄 자료 없음"))}
	if int(host.schedule_level()) < int(definitions.limit_level): return {"ok":false,"reason":unavailable_text(int(definitions.limit_level)),"definitions":definitions}
	return {"ok":true,"definitions":definitions}

## Hunting-frame check (AUTO on, phase idle). True when the schedule acted.
func try_return(schedule: Dictionary) -> bool:
	if paused or not schedule.get("enabled",false) or schedule.get("phase") != "idle": return false
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false): _pause(str(definitions.get("reason","원본 스케줄 자료 없음"))); return false
	# CancelByOverWeight: the original only cancels on weight; it never returns.
	if host.schedule_overweight(): return _cancel(schedule,definitions,CANCEL_OVER_WEIGHT)
	if int(host.schedule_occupied_slots()) < int(definitions.slot_capacity): return false
	if int(host.schedule_level()) < int(definitions.limit_level): _pause(unavailable_text(int(definitions.limit_level))); return false
	var key: String = str(host.schedule_scroll_key(int(definitions.scroll_id)))
	if key.is_empty(): return _cancel(schedule,definitions,CANCEL_LACK_COST)
	# Only a travel lock (the 2 s portal cooldown set on every map arrival, or
	# the movement lock while a map loads) is waited out: the run retries on a
	# later hunting frame, nothing is saved or used. Every other refusal
	# (stun, fear, hold, a charging skill, death, no-return Lands) is not
	# retried: the scroll owner refuses it below and the run cancels with
	# that reason.
	var block: String = str(host.schedule_return_block())
	if block in RETRY_BLOCKS:
		_wait_for(block)
		return false
	waiting_block = ""
	var record: Dictionary = host.schedule_record_position()
	if not valid_record(record,true): return _cancel(schedule,definitions,"","사냥 위치를 기록할 수 없어 스케줄을 중단했습니다")
	var next: Dictionary = schedule.duplicate(true)
	next.merge({"phase":"returned","run_id":int(schedule.run_id)+1,"report":RETURN_FULL,"record":record},true)
	if not host.schedule_save(next): _pause("스케줄 저장 실패 · 이전 상태 보존"); return false
	var used: Dictionary = host.schedule_use_return_scroll(key)
	if not used.get("ok",false):
		# Nothing moved: the debit was refused by the existing scroll owner.
		var reason: String = str(used.get("reason",used.get("message","")))
		# The owner reported a transient movement state: restore the pre-run
		# record and retry later instead of cancelling.
		var refused_block: String = str(used.get("movement_block",""))
		if refused_block in RETRY_BLOCKS and _wait_for(refused_block,reason):
			if not host.schedule_save(schedule): _pause("스케줄 저장 실패 · 이전 상태 보존")
			return false
		return _cancel(next,definitions,CANCEL_LACK_COST if used.get("lack_cost",false) else "",reason)
	waiting_block = ""
	_step("return",{"report":RETURN_FULL,"text":report_text(definitions,RETURN_FULL),"scroll":key,"record":record})
	host.schedule_message(report_text(definitions,RETURN_FULL))
	return true

## Town/re-entry steps, one per call (also while AUTO is off after arrival).
func advance(schedule: Dictionary) -> bool:
	if paused or not schedule.get("enabled",false): return false
	var phase: String = str(schedule.get("phase","idle"))
	if phase == "idle": return false
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false): _pause(str(definitions.get("reason","원본 스케줄 자료 없음"))); return false
	if phase == "returned":
		# TODO (a)-2: 자동 복구 runs here, before 자동 보관.
		var next: Dictionary = schedule.duplicate(true)
		next["phase"] = "stocked"
		var stocked: Dictionary = host.schedule_stock(bool(schedule.deposit),bool(schedule.sell),next)
		if not stocked.get("ok",false): return _cancel(schedule,definitions,CANCEL_NPC_SHOP,str(stocked.get("reason","")))
		_step("deposit",{"items":stocked.get("deposit",[]),"enabled":bool(schedule.deposit)})
		_step("sell",{"items":stocked.get("sell",[]),"payment":int(stocked.get("payment",0)),"enabled":bool(schedule.sell)})
		# TODO (a)-2: 자동 구매 (마법 주문서 상인, then 잡화상) runs here.
		return true
	if phase == "stocked":
		var entered: Dictionary = host.schedule_reenter(schedule.record)
		if not entered.get("ok",false): return _cancel(schedule,definitions,"",str(entered.get("reason","사냥터 재입장 실패")))
		var done: Dictionary = schedule.duplicate(true)
		done.merge({"phase":"idle","completed_run_id":int(schedule.run_id),"record":{}},true)
		if not host.schedule_save(done): _pause("스케줄 저장 실패 · 재입장 후 상태 확인 필요"); return false
		host.schedule_set_auto(true)
		_step("reenter",{"record":schedule.record})
		_step("resume",{"auto":true})
		return true
	return false

## The player switched AUTO off during a run: CancelByUserInput.
func user_stopped(schedule: Dictionary) -> void:
	if not schedule.get("enabled",false) or schedule.get("phase") == "idle": return
	var definitions: Dictionary = host.schedule_definitions()
	_cancel(schedule,definitions,CANCEL_USER_INPUT)

func _cancel(schedule: Dictionary, definitions: Dictionary, report: String, detail: String = "") -> bool:
	var text: String = report_text(definitions,report) if not report.is_empty() else ""
	if not detail.is_empty(): text = detail if text.is_empty() else text+" · "+detail
	var next: Dictionary = schedule.duplicate(true)
	next.merge({"phase":"idle","record":{},"report":report},true)
	host.schedule_save(next)
	host.schedule_set_auto(false)
	_step("cancel",{"report":report,"text":text})
	_pause(text)
	return true

## True while `block` (a movement state name) holds the return. Prints one
## diagnostic per new blocking state, and a "wait" step for listeners.
func _wait_for(block: String, reason: String = "") -> bool:
	if block.is_empty():
		waiting_block = ""
		return false
	if block != waiting_block:
		waiting_block = block
		print("SCHEDULE_RETURN_WAIT ",JSON.stringify({"block":block,"reason":reason}))
		_step("wait",{"block":block,"reason":reason})
	return true

func _pause(message: String) -> void:
	if paused: return
	paused = true
	status = message
	host.schedule_message(message)

func _step(name: String, detail: Dictionary) -> void:
	last_step = name
	host.schedule_step(name,detail)
