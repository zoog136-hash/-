extends RefCounted
## Original 523 스케줄(AutoSchedule) return route for automatic maintenance.
## Phase (a)-1: ReturnByFullInventory → return scroll → 자동 보관 → 자동 판매 →
## 사냥터 재입장. Phase (a)-2 (this file): ReturnBySaveLife / CancelBySaveLife,
## ReturnByDead / CancelByDead (사망 시 스케줄 유지 within the free restore
## count), town step 1 자동 복구 (AutoRestoreExp / AutoRestoreItem), town step
## 5 자동 구매 - 잡화상 (BuyMerchant) with ReturnByLackItems and "스케줄 시작 전
## 부족한 소모품 구매 먼저 시작".
##
## Original basis (read at runtime from the original definition tables; no
## original value or string is committed here):
## - ConstantData PowerSavingModeReturnScrollItemClassID: the return scroll an
##   automatic town return uses (UI: the return scroll is used automatically).
## - ConstantData ScheduleLevelLimit: below it the schedule route is
##   unavailable (ServerAutoScheduleLimitLevel is the server-run 무접속 플레이's).
## - ConstantData MaxExtendableInventorySlotCount: the bag size the existing
##   inventory readout uses (lineage_inventory_ui._slot_capacity).
## - ConstantData AutoBuyMaxCount: the most auto-buy registrations (TWILIGHT
##   reading of the coordinator's evidence; see the PR's 미해석 list).
## - AutoScheduleReportType rows (ID, Name, Desc, Message): every report text.
## The original town order is 자동 복구 → 자동 보관 → 자동 판매 → 자동 구매(마법
## 주문서 상인) → 자동 구매(잡화상) → 재입장, only checked options run.
## 미해석 (not run, nothing guessed): 자동 구매 - 마법 주문서 상인 (BuyMagic; the
## merchant's identity is not pinned), AutoEquipItem (TWILIGHT death losses
## never take a worn item), paid EXP restore once the free count is spent,
## and the meaning of ScheduleAutoReturnItem / ScheduleReturnItemCostlimit (read and
## reported only).
## Phase (a)-3 (2026-12-10): ReturnByTimeExpired. AutoScheduleCategory.
## CategorylimitTime is each category's daily hunting time; the time hunted
## per category is kept in the schedule save (time_day / time_used) and starts
## over on TWILIGHT's one game calendar (quest_service.korean_daily_key: 05:00
## Korea time, a clock moved backwards never resets). When the category of the
## running schedule has no time left the schedule returns (the same scroll
## route, report ReturnByTimeExpired), runs the town steps and ends there
## without re-entry. The unit of CategorylimitTime is not stated by the table:
## it is used only when an original text states the same durations
## (time_limits_from); otherwise the time return stays 미해석 and never runs.
## Schedule list (SCHEDULE_POPUP_HELP PANEL_SET: the grounds are hunted by
## priority): when the running category's time is used up, the town steps end at
## the first ground of the active list that may still be hunted today instead of
## stopping (UITextData 45054: a ground that does not qualify is left out and
## the rest go on). Stop ("모든 스케줄이 완료되어") only when none is left.
## CancelByLackPotion: no HP potion is left. 자동 구매 (ReturnByLackItems) and
## 자동 귀환 (at its set HP) come first; a town visit that ends without a potion,
## or neither being on, stops the schedule with the original text.
##
## The machine is host driven: every world effect goes through `host`
## (inventory_maintenance.gd in the game, a fixture in tests), so the steps
## below are the whole policy.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const WEIGHT_PENALTY = preload("res://scripts/combat/weight_penalty523.gd")
const MODE: String = "original_auto_schedule_return_v1"
## [ConstantData ID, expected original Name]. Values are read at runtime.
const RETURN_SCROLL: Array = [51612,"PowerSavingModeReturnScrollItemClassID"]
const LIMIT_LEVEL: Array = [52444,"ScheduleLevelLimit"]
const SLOT_CAPACITY: Array = [851,"MaxExtendableInventorySlotCount"]
const AUTO_RETURN_ITEM: Array = [52424,"ScheduleAutoReturnItem"]
const RETURN_ITEM_COST_LIMIT: Array = [52434,"ScheduleReturnItemCostlimit"]
const AUTO_BUY_MAX: Array = [41214,"AutoBuyMaxCount"]
const REPORT_TABLE: String = "AutoScheduleReportType"
## Report types this phase uses (by original Name).
const RETURN_FULL: String = "ReturnByFullInventory"
const CANCEL_LACK_COST: String = "CancelByLackCost"
const CANCEL_OVER_WEIGHT: String = "CancelByOverWeight"
const CANCEL_NPC_SHOP: String = "CancelByNpcShop"
const CANCEL_USER_INPUT: String = "CancelByUserInput"
const REPORTS: Array[String] = [RETURN_FULL,CANCEL_LACK_COST,CANCEL_OVER_WEIGHT,CANCEL_NPC_SHOP,CANCEL_USER_INPUT]
## Phase (a)-2 report types. Each feature runs only while its own rows are in
## the original table (feature_reports); phase (a)-1 never depends on them.
const RETURN_SAVE_LIFE: String = "ReturnBySaveLife"
const CANCEL_SAVE_LIFE: String = "CancelBySaveLife"
const RETURN_DEAD: String = "ReturnByDead"
const CANCEL_DEAD: String = "CancelByDead"
const RETURN_LACK_ITEMS: String = "ReturnByLackItems"
const BUY_MERCHANT: String = "BuyMerchant"
const AUTO_RESTORE_EXP: String = "AutoRestoreExp"
const AUTO_RESTORE_ITEM: String = "AutoRestoreItem"
## BuyMagic / AutoEquipItem: read and reported only (미해석 steps).
## ReturnByTimeExpired: phase (a)-3 (feature "time").
const BUY_MAGIC: String = "BuyMagic"
const AUTO_EQUIP_ITEM: String = "AutoEquipItem"
const RETURN_TIME_EXPIRED: String = "ReturnByTimeExpired"
const CANCEL_LACK_POTION: String = "CancelByLackPotion"
const CANCEL_FULL: String = "CancelByFullInventory"
const CANCEL_FAIL_TELEPORT: String = "CancelByFailTeleport"
const CANCEL_LOCK_CURRENCY: String = "CancelByLockCurrency"
const CANCEL_DISCONNECTED: String = "CancelByDisconnected"
const JOIN_HUNTING: String = "JoinHunting"
const STOP: String = "Stop"
const PHASE2_REPORTS: Array[String] = [RETURN_SAVE_LIFE,CANCEL_SAVE_LIFE,RETURN_DEAD,CANCEL_DEAD,RETURN_LACK_ITEMS,BUY_MERCHANT,AUTO_RESTORE_EXP,AUTO_RESTORE_ITEM,BUY_MAGIC,AUTO_EQUIP_ITEM,RETURN_TIME_EXPIRED,
	CANCEL_LACK_POTION,CANCEL_FULL,CANCEL_FAIL_TELEPORT,CANCEL_LOCK_CURRENCY,CANCEL_DISCONNECTED,JOIN_HUNTING,STOP]
## The reports each phase (a)-2 feature needs.
const FEATURES: Dictionary = {
	"save_life":[RETURN_SAVE_LIFE,CANCEL_SAVE_LIFE],
	"dead":[RETURN_DEAD,CANCEL_DEAD],
	"restore":[AUTO_RESTORE_EXP,AUTO_RESTORE_ITEM],
	"buy":[BUY_MERCHANT,RETURN_LACK_ITEMS],
	"potion":[CANCEL_LACK_POTION],
	"full":[CANCEL_FULL]}
## Bound of a saved registration list (validation only; the registration
## limit itself is the original AutoBuyMaxCount).
const BUY_LIST_BOUND: int = 256
## idle: hunting. dead: died on the schedule and kept (resurrection next).
## returned: in town after the return (restore/deposit/sale next). stocked:
## deposit/sale committed (auto-buy and re-entry next).
const PHASES: Array[String] = ["idle","dead","returned","stocked"]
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
## This town visit stored and sold nothing.
var _stocked_nothing: bool = false

func configure(value: Object) -> void:
	host = value

## Phase (a)-2 options (added 2026-12-10; saves without them load with these
## defaults): save_life_percent 0 = 자동 귀환 off, else return at HP <= that
## percent; keep_on_death = 사망 시 스케줄 유지; restore = 자동 복구; buy = 자동
## 구매 - 잡화상 with buy_list [{item_class_id, offer_id, key, count}];
## buy_first = 스케줄 시작 전 부족한 소모품 구매 먼저 시작.
const OPTION_DEFAULTS: Dictionary = {"save_life_percent":0,"keep_on_death":false,"restore":false,"buy":false,"buy_first":false,"buy_list":[]}
## Phase (a)-3 hunting-time state (added 2026-12-10; saves without it load with
## these defaults): hunt_category = AutoScheduleCategory.ID of the hunting
## ground the schedule last started (0 = none); time_day = the game-calendar
## day of time_used; time_used = {"<category ID>": hunted seconds that day}.
const TIME_DEFAULTS: Dictionary = {"hunt_category":0,"time_day":0,"time_used":{}}
## Bound of the saved per-category map (validation only; the original table
## has a handful of categories).
const TIME_CATEGORY_BOUND: int = 64

## started_here (saves without it load as false): the 스케줄 window's start turned
## `enabled` on, so the end of that schedule turns it off again. A route the
## player switched on in the settings screen keeps its own `enabled`.
const STARTED: String = "started_here"

static func fresh() -> Dictionary:
	var result: Dictionary = {"mode":MODE,"enabled":false,STARTED:false,"deposit":true,"sell":true,"phase":"idle","run_id":0,"completed_run_id":0,"report":"","record":{}}
	result.merge(OPTION_DEFAULTS.duplicate(true))
	result.merge(TIME_DEFAULTS.duplicate(true))
	return result

static func _whole(value: Variant, low: float = 0.0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= low and float(value) <= 9007199254740991.0

# Optional character settings. ConstantData 52404 AutoScheduleSlotSize
# bounds each manual list. RegisterCount is for automatic registration only.
const MANUAL_SLOTS := 10
static func valid_presets(value: Variant) -> bool:
	if not value is Dictionary or not _whole(value.get("active"),1) or value.active > 3: return false
	if not value.get("lists") is Array or value.lists.size() != 3: return false
	for entries: Variant in value.lists:
		if not entries is Array or entries.size() > MANUAL_SLOTS: return false
		var seen := {}
		for id: Variant in entries:
			if not _whole(id,1) or seen.has(int(id)): return false
			seen[int(id)] = true
	return true

static func valid(raw: Variant) -> bool:
	if not raw is Dictionary: return false
	if raw.is_empty(): return true
	if raw.get("mode") != MODE: return false
	for key: String in ["enabled","deposit","sell"]:
		if not raw.get(key) is bool: return false
	if not raw.get("phase") in PHASES or not raw.get("report") is String: return false
	if not _whole(raw.get("run_id")) or not _whole(raw.get("completed_run_id")) or raw.completed_run_id > raw.run_id: return false
	for key: String in ["keep_on_death","restore","buy","buy_first",STARTED]:
		if raw.has(key) and not raw[key] is bool: return false
	if raw.has("save_life_percent") and (not _whole(raw.save_life_percent) or float(raw.save_life_percent) > 100.0): return false
	if raw.has("presets") and not valid_presets(raw.presets): return false
	if raw.has("buy_list") and not valid_buy_list(raw.buy_list): return false
	for key: String in ["hunt_category","time_day"]:
		if raw.has(key) and not _whole(raw[key]): return false
	if raw.has("time_used") and not valid_time_used(raw.time_used): return false
	return valid_record(raw.get("record"), raw.phase != "idle")

static func valid_buy_list(raw: Variant) -> bool:
	if not raw is Array or raw.size() > BUY_LIST_BOUND: return false
	var seen: Dictionary = {}
	for entry: Variant in raw:
		if not entry is Dictionary: return false
		for key: String in ["item_class_id","offer_id","count"]:
			if not _whole(entry.get(key),1.0): return false
		if not entry.get("key") is String or str(entry.key).is_empty(): return false
		if seen.has(int(entry.item_class_id)): return false
		seen[int(entry.item_class_id)] = true
	return true

static func valid_time_used(raw: Variant) -> bool:
	if not raw is Dictionary or raw.size() > TIME_CATEGORY_BOUND: return false
	for key: Variant in raw:
		if not key is String or not str(key).is_valid_int() or int(key) <= 0 or str(int(key)) != str(key): return false
		if not _whole(raw[key]): return false
	return true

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
		if not name in REPORTS and not name in PHASE2_REPORTS: continue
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
	var buy_max: Dictionary = constant(AUTO_BUY_MAX)
	var time: Dictionary = time_limits(reports)
	return {"ok":true,"time":time,"scroll_id":int(scroll.value),"limit_level":int(limit.value),"slot_capacity":int(slots.value),"reports":reports,
		"auto_buy_max":int(buy_max.value) if buy_max.ok else 0,
		# 미해석: read and reported only (no rule uses them).
		"auto_return_item":constant(AUTO_RETURN_ITEM),"return_item_cost_limit":constant(RETURN_ITEM_COST_LIMIT)}

## Whether a phase (a)-2 feature has its original report rows (and, for the
## auto-buy, its original AutoBuyMaxCount).
## Phase (a)-3 "time" (ReturnByTimeExpired) needs its report row and the
## resolved per-category limits (time_limits).
static func feature(definitions: Dictionary, name: String) -> bool:
	if name == "time":
		return definitions.get("ok",false) and definitions.get("reports",{}).has(RETURN_TIME_EXPIRED) and bool(definitions.get("time",{}).get("ok",false))
	if not definitions.get("ok",false) or not FEATURES.has(name): return false
	for report: String in FEATURES[name]:
		if not definitions.get("reports",{}).has(report): return false
	return name != "buy" or int(definitions.get("auto_buy_max",0)) > 0

static func report_text(definitions: Dictionary, name: String) -> String:
	return str(definitions.get("reports",{}).get(name,{}).get("text",name))

# --- Phase (a)-3: ReturnByTimeExpired (AutoScheduleCategory.CategorylimitTime)

const CATEGORY_TABLE: String = "AutoScheduleCategory"
const LIMIT_FIELD: String = "CategorylimitTime"
## Seconds per CategorylimitTime unit for each unit an original text can
## confirm ("millisecond": the value is divided by 1000).
const LIMIT_UNITS: Dictionary = {"millisecond":0,"second":1,"minute":60,"hour":3600}
## A reviewed pin of the unit (a LIMIT_UNITS key) once a pack run shows it;
## "" = derive it from the original texts only (time_limits_from).
## Pinned "hour" from the 523 pack run of 2026-12-10 (#1658): the original
## rows are Field 5, Hadin 12, Bookmark 5 (IsWorking false), others 0. The
## hunt tab's own label SCHEDULE_TAP_HUNT\ND_HUNT\LABEL_TIME_NUM reads
## "0 / 5 시간" (Field 5 = 5 hours) and the tooltip PANEL_1 says "아덴 필드와
## 하딘의 텔레포트는 일일 이용 가능 시간이 제한되어 있으며, 05시에 초기화 됩니다."
## No text states Hadin's 12 hours, so the every-value text match alone left
## it open; the pack test checks that Field's limit under this pin equals a
## stated original duration.
const PINNED_LIMIT_UNIT: String = "hour"
## UIStaticTextData_Korean rows whose TextDesc starts with this are the
## schedule window's own texts (Schedule_All, its tabs, lists and tooltip).
const SCHEDULE_TEXT_PREFIX: String = "SCHEDULE"
static var _schedule_texts: Array = []
static var _schedule_texts_read: bool = false

## The original texts that can state a schedule duration: the schedule
## window's UIStaticTextData_Korean rows ([TextDesc, Text]), read once.
static func schedule_texts() -> Array:
	if _schedule_texts_read: return _schedule_texts
	if SOURCE.not_installed(): return []
	_schedule_texts = schedule_texts_from(SOURCE.rows(OPTION_TEXT_TABLE))
	_schedule_texts_read = true
	return _schedule_texts

## One of them by its TextDesc (upper case).
static func schedule_text(key: String, fallback: String = "") -> String:
	for entry: Array in schedule_texts():
		if entry[0] == key: return str(entry[1])
	return fallback

static func schedule_texts_from(rows: Array) -> Array:
	var result: Array = []
	for row: Variant in rows:
		if not row is Dictionary: continue
		var key: String = str(row.get("TextDesc","")).strip_edges().to_upper()
		var text: Variant = row.get("Text")
		if key.begins_with(SCHEDULE_TEXT_PREFIX) and text is String and not str(text).strip_edges().is_empty():
			result.append([key,str(text).strip_edges()])
	return result

## Durations (in minutes) a Korean text states: "N시간", "N시간 M분", "N분".
static func text_minutes(text: String) -> Array[int]:
	var result: Array[int] = []
	var hours := RegEx.create_from_string("(\\d+)\\s*시간(?:\\s*(\\d+)\\s*분)?")
	var covered: Array = []
	for found: RegExMatch in hours.search_all(text):
		var minutes: int = int(found.get_string(1))*60
		if not found.get_string(2).is_empty(): minutes += int(found.get_string(2))
		result.append(minutes)
		covered.append([found.get_start(),found.get_end()])
	var bare := RegEx.create_from_string("(\\d+)\\s*분")
	for found: RegExMatch in bare.search_all(text):
		var inside: bool = false
		for span: Array in covered:
			if found.get_start() >= int(span[0]) and found.get_end() <= int(span[1]): inside = true
		if not inside: result.append(int(found.get_string(1)))
	return result

## Minutes `raw` stands for in `unit`, or -1 when it is not a whole minute.
static func _unit_minutes(raw: int, unit: String) -> int:
	match unit:
		"millisecond": return raw/60000 if raw % 60000 == 0 else -1
		"second": return raw/60 if raw % 60 == 0 else -1
		"minute": return raw
		"hour": return raw*60
	return -1

static func limit_seconds_of(raw: int, unit: String) -> int:
	if raw <= 0 or not LIMIT_UNITS.has(unit): return -1
	return raw/1000 if unit == "millisecond" else raw*int(LIMIT_UNITS[unit])

## The per-category limits from the original rows. `categories` are the
## AutoScheduleCategory rows, `texts` [[key, text], ...] original Korean
## texts (the categories' DescData, the ReturnByTimeExpired report text and
## the schedule window's UI texts). The unit is `pinned` (PINNED_LIMIT_UNIT),
## else the one unit under which every positive CategorylimitTime equals a
## duration an original text states ("text_match"); anything else is 미해석
## (ok=false: the time return never runs). A category whose
## CategorylimitTime is <= 0 has no time return (its meaning is 미해석).
static func time_limits_from(categories: Array, texts: Array, pinned: String = PINNED_LIMIT_UNIT) -> Dictionary:
	var rows: Dictionary = {}
	var values: Dictionary = {}
	for row: Variant in categories:
		if not row is Dictionary or not row.has("ID"): continue
		var raw: Variant = row.get(LIMIT_FIELD)
		var id: int = _desc_id(row.ID)
		if id <= 0 or not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw) != floorf(float(raw)): continue
		rows[id] = {"id":id,"name":str(row.get("Name","")),"raw":int(raw),"is_working":bool(row.get("IsWorking",false)),"seconds":-1}
		if int(raw) > 0: values[int(raw)] = true
	var stated: Dictionary = {}
	var evidence: Array = []
	for entry: Variant in texts:
		if not entry is Array or entry.size() != 2: continue
		var minutes: Array[int] = text_minutes(str(entry[1]))
		if minutes.is_empty(): continue
		evidence.append({"key":str(entry[0]),"text":str(entry[1]),"minutes":minutes})
		for value: int in minutes: stated[value] = true
	var result: Dictionary = {"ok":false,"unit":"","unit_source":"","reason":"","categories":rows,"evidence":evidence}
	if rows.is_empty():
		result.reason = "원본 AutoScheduleCategory.CategorylimitTime 없음"
		return result
	if values.is_empty():
		result.reason = "양수 CategorylimitTime 없음 · 의미 미해석"
		return result
	var unit: String = ""
	if not pinned.is_empty():
		if not LIMIT_UNITS.has(pinned):
			result.reason = "고정 단위 오류: "+pinned
			return result
		unit = pinned
		result.unit_source = "pinned"
	else:
		var matching: Array[String] = []
		for candidate: String in LIMIT_UNITS:
			var all: bool = true
			for value: int in values:
				var minutes: int = _unit_minutes(value,candidate)
				if minutes <= 0 or not stated.has(minutes):
					all = false
					break
			if all: matching.append(candidate)
		if matching.size() != 1:
			result.reason = "CategorylimitTime 단위 미해석 · 원본 문구의 시간과 일치하는 단위 %d개" % matching.size()
			return result
		unit = matching[0]
		result.unit_source = "text_match"
	for id: int in rows: rows[id].seconds = limit_seconds_of(int(rows[id].raw),unit)
	result.ok = true
	result.unit = unit
	return result

## time_limits_from over the original tables (no pack: ok=false, nothing
## guessed). `reports` = report_rows() (for the ReturnByTimeExpired text).
static func time_limits(reports: Dictionary) -> Dictionary:
	if SOURCE.not_installed(): return {"ok":false,"unit":"","unit_source":"","reason":"원본 정의 미설치","categories":{},"evidence":[]}
	var categories: Array[Dictionary] = SOURCE.rows(CATEGORY_TABLE)
	var texts: Array = []
	for row: Dictionary in categories:
		var id: int = _desc_id(row.get("DescID",0))
		if id > 0: texts.append(["%s#%d.DescID→%s#%d" % [CATEGORY_TABLE,int(row.get("ID",0)),DESC_TABLE,id],str(SOURCE.row(DESC_TABLE,id).get("Description","")).strip_edges()])
	if reports.has(RETURN_TIME_EXPIRED): texts.append([RETURN_TIME_EXPIRED+"."+str(reports[RETURN_TIME_EXPIRED].source),str(reports[RETURN_TIME_EXPIRED].text)])
	texts.append_array(schedule_texts())
	var result: Dictionary = time_limits_from(categories,texts)
	print("SCHEDULE_TIME_LIMIT_DEFINITIONS ",JSON.stringify({"ok":result.ok,"unit":result.unit,"unit_source":result.unit_source,"reason":result.reason,"categories":result.categories.values()}))
	return result

## Seconds of category `id` per day, or -1 (no limit applies / 미해석).
static func category_limit(definitions: Dictionary, id: int) -> int:
	if not feature(definitions,"time") or id <= 0: return -1
	return int(definitions.time.categories.get(id,{}).get("seconds",-1))

## Seconds hunted in category `id` on game day `day` (a saved earlier day
## counts as 0; a saved later day, from a clock moved back, is kept).
static func time_used(schedule: Dictionary, id: int, day: int) -> int:
	if int(schedule.get("time_day",0)) < day: return 0
	return int(schedule.get("time_used",{}).get(str(id),0))

## Seconds left today in category `id` (default: the schedule's running
## category), or -1 when no limit applies.
static func time_left(schedule: Dictionary, definitions: Dictionary, day: int, id: int = -1) -> int:
	if id < 0: id = int(schedule.get("hunt_category",0))
	var limit: int = category_limit(definitions,id)
	if limit < 0: return -1
	return maxi(0,limit-time_used(schedule,id,day))

## The schedule state after `seconds` more hunted in category `id` on game
## day `day`: a later day starts the map over (the 05:00 reset); an earlier
## day (clock moved back) never rewinds or resets it.
static func add_time(schedule: Dictionary, id: int, day: int, seconds: int) -> Dictionary:
	var next: Dictionary = schedule.duplicate(true)
	var used: Dictionary = next.get("time_used",{}).duplicate(true)
	if int(next.get("time_day",0)) < day:
		used = {}
		next["time_day"] = day
	if id > 0 and seconds > 0 and (used.has(str(id)) or used.size() < TIME_CATEGORY_BOUND):
		used[str(id)] = int(used.get(str(id),0))+seconds
	next["time_used"] = used
	return next


## Original option labels of the 스케줄 option tab: UIStaticTextData_Korean
## rows (columns TextDesc, Text) keyed by the client widget path in TextDesc.
## LABEL_1 is the option name, LABEL_2 its description line.
const OPTION_TEXT_TABLE: String = "UIStaticTextData_Korean"
const _OPTION_L: String = "SCHEDULE_TAP_OPTION\\ND_OPTION\\LISTVIEW_L\\"
const _OPTION_R: String = "SCHEDULE_TAP_OPTION\\ND_OPTION\\LISTVIEW_R\\"
const OPTION_LABELS: Dictionary = {
	"save_life":_OPTION_L+"PANEL_AUTOTELEPORT\\BTN_OFF\\LABEL_1",
	"save_life_desc":_OPTION_L+"PANEL_AUTOTELEPORT\\BTN_ON\\LABEL_2",
	"save_life_disabled":_OPTION_L+"PANEL_AUTOTELEPORT\\BTN_DISABLED\\LABEL",
	"buy_first":_OPTION_L+"PANEL_CONSUMABLE\\BTN_ON\\LABEL_1",
	"buy_first_desc":_OPTION_L+"PANEL_CONSUMABLE\\BTN_ON\\LABEL_2",
	"keep_on_death":_OPTION_L+"PANEL_MAINTAINSCHEDULE\\BTN_ON\\LABEL_1",
	"keep_on_death_desc":_OPTION_L+"PANEL_MAINTAINSCHEDULE\\BTN_ON\\LABEL_2",
	"restore":_OPTION_R+"PANEL_RESTORE\\BTN_ON\\LABEL_1",
	"restore_desc":_OPTION_R+"PANEL_RESTORE\\BTN_ON\\LABEL_2",
	"buy":_OPTION_R+"PANEL_BUY_ITEM\\BTN_ON\\LABEL_1",
	"buy_desc":_OPTION_R+"PANEL_BUY_ITEM\\BTN_ON\\LABEL_2",
	"help":"SCHEDULE_TOOLTIP\\ND\\PANEL_3\\LABEL_HELP"}
const _OPTION_TEXT_PREFIXES: Array[String] = ["SCHEDULE_TAP_OPTION\\","SCHEDULE_TOOLTIP\\"]
## Upper-case TextDesc -> Text of the schedule rows, read once per process
## after the pack is installed (21k rows are not rescanned per screen).
static var _option_texts: Dictionary = {}
static var _option_texts_read: bool = false

static func option_texts() -> Dictionary:
	if _option_texts_read: return _option_texts
	if SOURCE.not_installed(): return {}
	_option_texts = option_texts_from(SOURCE.rows(OPTION_TEXT_TABLE))
	_option_texts_read = true
	return _option_texts

static func option_texts_from(rows: Array) -> Dictionary:
	var result: Dictionary = {}
	for row: Variant in rows:
		if not row is Dictionary: continue
		var key: String = str(row.get("TextDesc","")).strip_edges().to_upper()
		var text: Variant = row.get("Text")
		if not text is String or str(text).strip_edges().is_empty(): continue
		for prefix: String in _OPTION_TEXT_PREFIXES:
			if key.begins_with(prefix): result[key] = str(text).strip_edges();break
	return result

## The original text of OPTION_LABELS[name], or "" when the row is missing.
static func option_label(name: String, texts: Dictionary = {}) -> String:
	if not OPTION_LABELS.has(name): return ""
	if texts.is_empty(): texts = option_texts()
	return str(texts.get(str(OPTION_LABELS[name]).to_upper(),""))

## `schedule` as a schedule that is over: a route the window started is off.
static func ended(schedule: Dictionary) -> Dictionary:
	if schedule.get(STARTED,false): schedule.merge({"enabled":false,STARTED:false},true)
	return schedule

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
## Order: ReturnBySaveLife (life first), ReturnByTimeExpired,
## CancelByOverWeight, ReturnByLackItems, CancelByLackPotion,
## ReturnByFullInventory (TWILIGHT order; the original order of the checks is 미해석).
func try_return(schedule: Dictionary) -> bool:
	if paused or not schedule.get("enabled",false) or schedule.get("phase") != "idle": return false
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false): _pause(str(definitions.get("reason","원본 스케줄 자료 없음"))); return false
	# 자동 귀환: HP at or below the set percent returns with the return item.
	var percent: int = int(schedule.get("save_life_percent",0))
	if percent > 0 and feature(definitions,"save_life") and host.schedule_hp_at_or_below(percent):
		return _return(schedule,definitions,RETURN_SAVE_LIFE,CANCEL_SAVE_LIFE)
	# ReturnByTimeExpired: the running category's daily CategorylimitTime is
	# used up (the host counts hunted time on the game calendar).
	if feature(definitions,"time") and _time_left(definitions) == 0:
		return _return(schedule,definitions,RETURN_TIME_EXPIRED)
	# CancelByOverWeight: no attack or spell above the weight limit.
	# With 자동 보관 / 자동 판매 on and something to store or sell, the run goes
	# to town for it first (TWILIGHT; the original table has only the cancel).
	if host.schedule_overweight(true):
		if host.schedule_stock_pending(schedule):
			var acted: bool = _return(schedule,definitions,RETURN_FULL,CANCEL_OVER_WEIGHT)
			if acted and not paused: host.schedule_message(WEIGHT_PENALTY.unable_text())
			return acted
		return _cancel(schedule,definitions,CANCEL_OVER_WEIGHT)
	# ReturnByLackItems: with 자동 구매 on, a registered item's count reaching 0
	# returns (town → 자동 구매 → 사냥터 재입장).
	if schedule.get("buy",false) and feature(definitions,"buy"):
		for entry: Dictionary in schedule.get("buy_list",[]):
			if int(host.schedule_owned(str(entry.key))) <= 0: return _return(schedule,definitions,RETURN_LACK_ITEMS,CANCEL_LACK_POTION if _lacks_potion(definitions) else CANCEL_LACK_COST)
	# CancelByLackPotion: 자동 구매 had its turn above; 자동 귀환 still takes the
	# player home at its set HP while a return item is left.
	if _lacks_potion(definitions) and (percent <= 0 or not feature(definitions,"save_life") or str(host.schedule_scroll_key(int(definitions.scroll_id))).is_empty()):
		return _cancel(schedule,definitions,CANCEL_LACK_POTION)
	if int(host.schedule_occupied_slots()) < int(definitions.slot_capacity): return false
	return _return(schedule,definitions,RETURN_FULL)

## The hours of the hunted 특수 던전 are spent and the dungeon sent the player
## home: ReturnByTimeExpired without a scroll. The town steps and the next
## ground of the list follow (that dungeon now refuses its own entry).
func land_closed(schedule: Dictionary, record: Dictionary) -> bool:
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false) or not valid_record(record,true): return _cancel(schedule,definitions,"","사냥 위치를 기록할 수 없어 스케줄을 중단했습니다")
	var next: Dictionary = schedule.duplicate(true)
	next.merge({"phase":"returned","run_id":int(schedule.run_id)+1,"report":RETURN_TIME_EXPIRED,"record":record},true)
	if not host.schedule_save(next): _pause("스케줄 저장 실패 · 이전 상태 보존"); return false
	waiting_block = ""
	_step("return",{"report":RETURN_TIME_EXPIRED,"text":report_text(definitions,RETURN_TIME_EXPIRED),"scroll":"","record":record})
	return true

## One return with `report`: the original return scroll (existing owner).
## Without a scroll the run stops with `lack_report`.
func _return(schedule: Dictionary, definitions: Dictionary, report: String, lack_report: String = CANCEL_LACK_COST) -> bool:
	if int(host.schedule_level()) < int(definitions.limit_level): _pause(unavailable_text(int(definitions.limit_level))); return false
	var key: String = str(host.schedule_scroll_key(int(definitions.scroll_id)))
	if key.is_empty(): return _cancel(schedule,definitions,lack_report)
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
	next.merge({"phase":"returned","run_id":int(schedule.run_id)+1,"report":report,"record":record},true)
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
		var stop: String = lack_report if used.get("lack_cost",false) or report == RETURN_SAVE_LIFE or lack_report == CANCEL_LACK_POTION else ""
		return _cancel(next,definitions,stop,reason)
	waiting_block = ""
	_step("return",{"report":report,"text":report_text(definitions,report),"scroll":key,"record":record})
	host.schedule_message(report_text(definitions,report))
	return true

## The player died (the death record is saved by the existing death runtime).
## `hunting` = AUTO was on when the death happened; `record` = where. With 사망
## 시 스케줄 유지 and a free restore left (kept only up to the remaining free
## restore count) the run continues as ReturnByDead: resurrection in the
## restart village, then the town steps. Otherwise CancelByDead.
func on_death(schedule: Dictionary, hunting: bool, record: Dictionary) -> bool:
	if not schedule.get("enabled",false): return false
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false) or not feature(definitions,"dead"): return false
	if schedule.get("phase") != "idle": return _cancel(schedule,definitions,CANCEL_DEAD)
	if not hunting: return false
	waiting_block = ""
	if not schedule.get("keep_on_death",false) or int(host.schedule_free_restore_remaining()) <= 0 or not host.schedule_death_saved() or not valid_record(record,true):
		return _cancel(schedule,definitions,CANCEL_DEAD)
	var next: Dictionary = schedule.duplicate(true)
	next.merge({"phase":"dead","run_id":int(schedule.run_id)+1,"report":RETURN_DEAD,"record":record},true)
	if not host.schedule_save(next): return _cancel(schedule,definitions,CANCEL_DEAD,"스케줄 저장 실패")
	paused = false
	status = ""
	_step("dead",{"report":RETURN_DEAD,"text":report_text(definitions,RETURN_DEAD),"record":record,"free_restore":int(host.schedule_free_restore_remaining())})
	host.schedule_message(report_text(definitions,RETURN_DEAD))
	return true

## 스케줄 시작 전 부족한 소모품 구매 먼저 시작: at the schedule start (AUTO on,
## hunting phase) the registered shortfall is bought first, in place.
func start_buy(schedule: Dictionary) -> bool:
	if paused or not schedule.get("enabled",false) or schedule.get("phase") != "idle": return false
	if not schedule.get("buy",false) or not schedule.get("buy_first",false): return false
	var definitions: Dictionary = host.schedule_definitions()
	if not feature(definitions,"buy"): return false
	return _buy(schedule,definitions,"buy_first").ok

## Town/re-entry steps, one per call (also while AUTO is off after arrival).
func advance(schedule: Dictionary) -> bool:
	if paused or not schedule.get("enabled",false): return false
	var phase: String = str(schedule.get("phase","idle"))
	if phase == "idle": return false
	var definitions: Dictionary = host.schedule_definitions()
	if not definitions.get("ok",false): _pause(str(definitions.get("reason","원본 스케줄 자료 없음"))); return false
	if phase == "dead":
		# The existing resurrection (restart village on a 523 field).
		var revived: Dictionary = host.schedule_resurrect()
		if not revived.get("ok",false): return _cancel(schedule,definitions,CANCEL_DEAD,str(revived.get("message",revived.get("reason",""))))
		var town: Dictionary = schedule.duplicate(true)
		town["phase"] = "returned"
		if not host.schedule_save(town): _pause("스케줄 저장 실패 · 부활 후 상태 확인 필요"); return false
		_step("resurrect",{"report":RETURN_DEAD,"message":str(revived.get("message",""))})
		return true
	if phase == "returned":
		# Town step 1 자동 복구 (existing death recovery; idempotent: claimed
		# records are skipped), then 2 자동 보관 and 3 자동 판매.
		if schedule.get("restore",false) and feature(definitions,"restore"):
			var restored: Dictionary = host.schedule_restore()
			for kind: String in ["exp","item"]:
				var report: String = AUTO_RESTORE_EXP if kind == "exp" else AUTO_RESTORE_ITEM
				var done: Array = restored.get(kind,[])
				_step("restore_"+kind,{"report":report,"text":report_text(definitions,report) if not done.is_empty() else "","restored":done,"skipped":restored.get(kind+"_skipped",[])})
				if not done.is_empty(): host.schedule_message(report_text(definitions,report))
		var next: Dictionary = schedule.duplicate(true)
		next["phase"] = "stocked"
		var stocked: Dictionary = host.schedule_stock(bool(schedule.deposit),bool(schedule.sell),next)
		if not stocked.get("ok",false): return _cancel(schedule,definitions,CANCEL_NPC_SHOP,str(stocked.get("reason","")))
		_stocked_nothing = stocked.get("deposit",[]).is_empty() and stocked.get("sell",[]).is_empty()
		_step("deposit",{"items":stocked.get("deposit",[]),"enabled":bool(schedule.deposit)})
		_step("sell",{"items":stocked.get("sell",[]),"payment":int(stocked.get("payment",0)),"enabled":bool(schedule.sell)})
		return true
	if phase == "stocked":
		# ReturnByTimeExpired: no re-entry into a category with no time left
		# (also after another return when the time ran out). The next ground of
		# the active list follows, or the schedule ends in town.
		var expired: bool = str(schedule.get("report","")) == RETURN_TIME_EXPIRED or (feature(definitions,"time") and _time_left(definitions) == 0)
		if expired:
			if last_step != "heal_wait":
				var next_ground: Dictionary = _next_ground()
				if next_ground.is_empty(): return _end_time_expired(schedule,definitions)
				if next_ground.has("report"): return _cancel(schedule,definitions,str(next_ground.report),str(next_ground.get("reason","")))
			# The arrival's portal cooldown also holds the next ground's teleport.
			if host.schedule_return_block() in RETRY_BLOCKS: _wait_for(str(host.schedule_return_block())); return false
			waiting_block = ""
		# A full bag of which nothing was stored or sold would only return again.
		if _stocked_nothing and str(schedule.get("report","")) == RETURN_FULL and feature(definitions,"full") and int(host.schedule_occupied_slots()) >= int(definitions.slot_capacity):
			return _cancel(schedule,definitions,CANCEL_FULL)
		# Still too heavy after storing and selling: the field would only end it.
		if host.schedule_overweight(): return _cancel(schedule,definitions,CANCEL_OVER_WEIGHT)
		# No potion and nothing left to buy: stop here, not back in the field.
		if _lacks_potion(definitions) and not _buy_pending(schedule,definitions): return _cancel(schedule,definitions,CANCEL_LACK_POTION)
		# TWILIGHT 근사 (원본 규칙 미해석): with 자동 귀환 on, re-entry waits in
		# town while HP is still at or below the set percent, so a low-HP
		# return cannot loop return scrolls.
		var percent: int = int(schedule.get("save_life_percent",0))
		if percent > 0 and feature(definitions,"save_life") and host.schedule_hp_at_or_below(percent):
			if last_step != "heal_wait": _step("heal_wait",{"percent":percent})
			return false
		# Town step 5 자동 구매 - 잡화상 (BuyMerchant). Step 4 (마법 주문서
		# 상인, BuyMagic) is 미해석 and never runs.
		if schedule.get("buy",false) and feature(definitions,"buy"):
			if not _buy(schedule,definitions,"buy").ok: return true
			if _lacks_potion(definitions): return _cancel(schedule,definitions,CANCEL_LACK_POTION)
			# What was bought may be too heavy to hunt with: nothing is paid for a
			# ground the run would end on at once.
			if host.schedule_overweight(): return _cancel(schedule,definitions,CANCEL_OVER_WEIGHT)
		if expired: return _enter_next(schedule,definitions)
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

## Seconds left in the running category today (-1: no limit applies). Hosts
## without hunting-time tracking (fixtures of earlier phases) have no limit.
func _time_left(definitions: Dictionary) -> int:
	return int(host.schedule_time_left(definitions)) if host.has_method("schedule_time_left") else -1

## Whether the player has no usable HP potion left (the host answers from its
## bag memo; hosts without it never lack one).
func _lacks_potion(definitions: Dictionary) -> bool:
	return feature(definitions,"potion") and host.has_method("schedule_has_potion") and not host.schedule_has_potion()

## Whether town step 5 still has a registered shortfall to buy.
func _buy_pending(schedule: Dictionary, definitions: Dictionary) -> bool:
	if not schedule.get("buy",false) or not feature(definitions,"buy"): return false
	for entry: Dictionary in schedule.get("buy_list",[]):
		if int(host.schedule_owned(str(entry.key))) < int(entry.count): return true
	return false

## The first ground of the active list that may be hunted now: {} = none;
## `wait` = a passing movement state; `report` = the original stop (cost).
func _next_ground() -> Dictionary:
	return host.schedule_next_ground() if host.has_method("schedule_next_ground") else {}

## The next ground's paid teleport in place of the re-entry.
func _enter_next(schedule: Dictionary, definitions: Dictionary) -> bool:
	var ground: Dictionary = _next_ground()
	if ground.is_empty(): return _end_time_expired(schedule,definitions)
	if ground.get("wait",false): return false
	if ground.has("report"): return _cancel(schedule,definitions,str(ground.report),str(ground.get("reason","")))
	var moved: Dictionary = host.schedule_enter_ground(ground)
	if not moved.get("ok",false): return _cancel(schedule,definitions,CANCEL_FAIL_TELEPORT,str(moved.get("reason","")))
	var done: Dictionary = schedule.duplicate(true)
	done.merge({"phase":"idle","completed_run_id":int(schedule.run_id),"record":{},"report":JOIN_HUNTING,"hunt_category":int(ground.category)},true)
	if not host.schedule_save(done): _pause("스케줄 저장 실패 · 재입장 후 상태 확인 필요"); return false
	host.schedule_set_auto(true)
	_step("next_ground",{"report":JOIN_HUNTING,"text":report_text(definitions,JOIN_HUNTING),"schedule":int(ground.id),"category":int(ground.category),"name":str(ground.get("name",""))})
	host.schedule_message("%s · %s" % [report_text(definitions,JOIN_HUNTING),str(ground.get("name",""))])
	return true

## The time-expired run ends in town after the town steps: phase idle, no
## re-entry, AUTO stays off, the category is cleared (a new 스케줄 시작
## sets one).
func _end_time_expired(schedule: Dictionary, definitions: Dictionary) -> bool:
	var done: Dictionary = schedule.duplicate(true)
	done.merge({"phase":"idle","completed_run_id":int(schedule.run_id),"record":{},"report":RETURN_TIME_EXPIRED,"hunt_category":0},true)
	ended(done)
	if not host.schedule_save(done): _pause("스케줄 저장 실패 · 이전 상태 보존"); return false
	host.schedule_set_auto(false)
	_step("time_expired_end",{"report":RETURN_TIME_EXPIRED,"text":report_text(definitions,RETURN_TIME_EXPIRED),"category":int(schedule.get("hunt_category",0))})
	if str(schedule.get("report","")) != RETURN_TIME_EXPIRED: host.schedule_message(report_text(definitions,RETURN_TIME_EXPIRED))
	if definitions.get("reports",{}).has(STOP): host.schedule_message(report_text(definitions,STOP))
	return true

## Buys each registered item's shortfall (count - owned) through the existing
## NPC merchant purchase. ok=false after a cancel (CancelByLackCost when the
## adena runs short, else CancelByNpcShop with the shop's reason;
## CancelByLackPotion with that reason while no HP potion is left).
func _buy(schedule: Dictionary, definitions: Dictionary, step_name: String) -> Dictionary:
	var lines: Array = []
	for entry: Dictionary in schedule.get("buy_list",[]):
		var owned: int = int(host.schedule_owned(str(entry.key)))
		var missing: int = int(entry.count)-owned
		if missing <= 0: continue
		var result: Dictionary = host.schedule_buy(entry,missing)
		if not result.get("ok",false):
			_cancel(schedule,definitions,CANCEL_LACK_POTION if _lacks_potion(definitions) else CANCEL_LACK_COST if result.get("lack_cost",false) else CANCEL_NPC_SHOP,str(result.get("reason","")))
			return {"ok":false}
		lines.append({"item_class_id":int(entry.item_class_id),"key":str(entry.key),"bought":int(result.get("quantity",missing)),"owned":int(host.schedule_owned(str(entry.key)))})
	_step(step_name,{"report":BUY_MERCHANT,"text":report_text(definitions,BUY_MERCHANT) if not lines.is_empty() else "","items":lines})
	if not lines.is_empty(): host.schedule_message(report_text(definitions,BUY_MERCHANT))
	return {"ok":true,"items":lines}

## The player switched AUTO off during a run: CancelByUserInput.
func user_stopped(schedule: Dictionary) -> void:
	if not schedule.get("enabled",false) or schedule.get("phase") == "idle": return
	var definitions: Dictionary = host.schedule_definitions()
	_cancel(schedule,definitions,CANCEL_USER_INPUT)

## The app was away long enough for an offline reward: the run is over, wherever
## it was. The caller's save writes it.
func stopped_away(schedule: Dictionary) -> bool:
	return _cancel(schedule,host.schedule_definitions(),CANCEL_DISCONNECTED,"",false)

func _cancel(schedule: Dictionary, definitions: Dictionary, report: String, detail: String = "", saves: bool = true) -> bool:
	var text: String = report_text(definitions,report) if not report.is_empty() else ""
	if not detail.is_empty(): text = detail if text.is_empty() else text+" · "+detail
	var next: Dictionary = schedule.duplicate(true)
	# A cancelled schedule is over: its category stops counting time.
	next.merge({"phase":"idle","record":{},"report":report,"hunt_category":0},true)
	ended(next)
	if saves: host.schedule_save(next)
	else: host._schedule_in_memory(next)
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
