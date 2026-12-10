extends SceneTree
## Original 523 스케줄 ReturnByTimeExpired: per-category hunting time
## (AutoScheduleCategory.CategorylimitTime), the 05:00 game-calendar reset and
## the schedule return when the time runs out.
## Without the pack: host fixtures and SYNTHETIC rows/texts only (not the
## original values); this proves the unit rule, the state, the save round trip
## and the step order, not the original tables.
## With the original definitions installed: SCHEDULE_TIME_LIMIT_* lines print
## the original rows and the unit decision for review (pack section).
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CALENDAR = preload("res://scripts/quests/quest_service.gd")
const RT = preload("res://tests/schedule_return_test.gd")
const SCROLL: String = RT.SCROLL
var checks: int = 0
var failures: Array[String] = []
var steps: Array[String] = []
var pack: bool = false

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("SCHEDULE_TIME_LIMIT_FAIL: "+label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	unit_rule()
	state_rules()
	time_loop()
	other_return_ends_when_time_is_out()
	unresolved_unit_never_returns()
	pack_section()
	print("SCHEDULE_TIME_LIMIT: %d checks, %d failures" % [checks,failures.size()])
	print("SCHEDULE_TIME_LIMIT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"pack":pack}))
	quit(0 if failures.is_empty() else 1)

## Synthetic AutoScheduleCategory rows (not the original values).
static func fixture_categories() -> Array:
	return [{"ID":1,"Name":"FixtureA","CategorylimitTime":7200,"IsWorking":true},
		{"ID":11,"Name":"FixtureB","CategorylimitTime":18000,"IsWorking":true},
		{"ID":21,"Name":"FixtureC","CategorylimitTime":0,"IsWorking":false}]

func unit_rule() -> void:
	check(SCHEDULE.text_minutes("하루 2시간 30분, 그 외 10분 · 3 시간") == [150,180,10],"durations in a Korean text: "+str(SCHEDULE.text_minutes("하루 2시간 30분, 그 외 10분 · 3 시간")))
	check(SCHEDULE.text_minutes("오전 5시에 초기화").is_empty(),"a clock time is not a duration")
	var texts: Array = [["FIXTURE\\A","하루 2시간 이용"],["FIXTURE\\B","최대 5시간"],["FIXTURE\\C","no number"]]
	var limits: Dictionary = SCHEDULE.time_limits_from(fixture_categories(),texts,"")
	print("SCHEDULE_TIME_LIMIT_FIXTURE ",JSON.stringify(limits))
	check(limits.ok and limits.unit == "second" and limits.unit_source == "text_match","the one unit under which every limit equals a stated duration (seconds here)")
	check(limits.categories[1].seconds == 7200 and limits.categories[11].seconds == 18000,"limits in seconds")
	check(limits.categories[21].seconds == -1,"CategorylimitTime 0: no time return")
	check(limits.evidence.size() == 2,"evidence lists the texts with durations")
	var none: Dictionary = SCHEDULE.time_limits_from(fixture_categories(),[["FIXTURE\\C","no number"]],"")
	check(not none.ok and "미해석" in none.reason and none.categories[1].seconds == -1,"no original text states the durations: unit 미해석, no limit")
	var partial: Dictionary = SCHEDULE.time_limits_from(fixture_categories(),[["FIXTURE\\A","2시간"]],"")
	check(not partial.ok,"one category's duration not stated: 미해석 (no partial guess)")
	var ambiguous: Dictionary = SCHEDULE.time_limits_from([{"ID":1,"CategorylimitTime":60}],[["X","1시간"],["Y","60시간"]],"")
	check(not ambiguous.ok and "2개" in ambiguous.reason,"two units fit: 미해석")
	var minutes: Dictionary = SCHEDULE.time_limits_from([{"ID":1,"CategorylimitTime":120}],[["X","2시간"]],"")
	check(minutes.ok and minutes.unit == "minute" and minutes.categories[1].seconds == 7200,"minute unit from text")
	var pinned: Dictionary = SCHEDULE.time_limits_from(fixture_categories(),[],"minute")
	check(pinned.ok and pinned.unit_source == "pinned" and pinned.categories[1].seconds == 7200*60,"a reviewed pin is used as is")
	check(not SCHEDULE.time_limits_from(fixture_categories(),[],"week").ok,"unknown pin refused")
	check(not SCHEDULE.time_limits_from([],texts,"").ok,"no category rows: unavailable")
	check(not SCHEDULE.time_limits_from([{"ID":1,"CategorylimitTime":0}],texts,"").ok,"no positive limit: 미해석")
	check(SCHEDULE.PINNED_LIMIT_UNIT == "hour","the unit pinned from the 523 pack run (hunt tab \"0 / 5 시간\" for Field 5)")
	var rows: Array = SCHEDULE.schedule_texts_from([{"TextDesc":"Schedule_All\\Nd_Time\\Label","Text":"fixture"},{"TextDesc":"OTHER\\X","Text":"2시간"},{"TextDesc":"SCHEDULE_X","Text":""}])
	check(rows == [["SCHEDULE_ALL\\ND_TIME\\LABEL","fixture"]],"only the schedule window's UI texts are read: "+str(rows))

func state_rules() -> void:
	var fresh: Dictionary = SCHEDULE.fresh()
	check(fresh.hunt_category == 0 and fresh.time_day == 0 and fresh.time_used == {} and SCHEDULE.valid(fresh),"fresh state has no category and no time")
	var old: Dictionary = fresh.duplicate(true)
	for key: String in SCHEDULE.TIME_DEFAULTS: old.erase(key)
	check(SCHEDULE.valid(old),"a schedule save without the time fields loads")
	var used: Dictionary = fresh.duplicate(true)
	used.merge({"hunt_category":11,"time_day":20000,"time_used":{"11":25,"1":3}},true)
	check(SCHEDULE.valid(JSON.parse_string(JSON.stringify(used))),"time state round-trips through JSON")
	for bad: Dictionary in [{"hunt_category":-1},{"time_day":1.5},{"time_used":{"0":1}},{"time_used":{"abc":1}},{"time_used":{"11":-1}},{"time_used":{"011":1}},{"time_used":[]},{"hunt_category":"11"}]:
		var broken: Dictionary = used.duplicate(true)
		broken.merge(bad,true)
		check(not SCHEDULE.valid(broken),"invalid time state rejected "+JSON.stringify(bad))
	# Daily reset on the game calendar; a clock moved back never resets.
	var day: int = 20000
	var a: Dictionary = SCHEDULE.add_time(fresh,11,day,10)
	check(a.time_day == day and a.time_used == {"11":10} and SCHEDULE.time_used(a,11,day) == 10,"time counted on its day")
	var b: Dictionary = SCHEDULE.add_time(a,11,day+1,4)
	check(b.time_day == day+1 and b.time_used == {"11":4},"the next game day starts over")
	check(SCHEDULE.time_used(a,11,day+1) == 0,"a saved earlier day reads as 0")
	var c: Dictionary = SCHEDULE.add_time(b,11,day,3)
	check(c.time_day == day+1 and c.time_used == {"11":7} and SCHEDULE.time_used(c,11,day) == 7,"clock moved back: the later saved day is kept, never reset")
	# 05:00 Korea time = 20:00 UTC is the boundary (the existing calendar).
	var before: int = Time.get_unix_time_from_datetime_string("2026-12-10T19:59:59")
	check(CALENDAR.korean_daily_key(before+1) == CALENDAR.korean_daily_key(before)+1,"the day changes at 05:00 KST")

## Synthetic definitions: the fixture report rows plus a resolved time table
## (category 11: 30 s, category 1: 60 s; not the original values).
var fixture_desc: Dictionary = {}
func describe(id: int) -> String: return str(fixture_desc.get(id,""))

func definitions(time_ok: bool = true) -> Dictionary:
	var rows: Array = []
	var id: int = 700
	for name: String in SCHEDULE.REPORTS+SCHEDULE.PHASE2_REPORTS:
		id += 1
		fixture_desc[9000+id] = "fixture "+name
		rows.append({"ID":id,"Name":name,"Desc":0,"Message":9000+id})
	var made: Dictionary = {"ok":true,"scroll_id":9001,"limit_level":30,"slot_capacity":4,"reports":SCHEDULE.report_rows_from(rows,describe),"auto_buy_max":2}
	var limits: Dictionary = SCHEDULE.time_limits_from([{"ID":1,"CategorylimitTime":1},{"ID":11,"CategorylimitTime":30}],[["FIXTURE","30분 · 1분"]] if time_ok else [],"")
	made["time"] = limits
	return made

func setup(time_ok: bool = true) -> Array:
	var host := RT.Host.new()
	host.hud.free();host.hud = RT.RecordingHud.new()
	root.add_child(host)
	var auto = AUTO.new();auto.configure(host)
	auto.source_rules.document = {}
	var m = RT.Maintenance.new();m.configure(auto);auto.maintenance = m
	m.test_unix_time = func() -> int: return host.now
	m.schedule_definitions_override = definitions(time_ok)
	m.schedule_step_listener = func(name: String, detail: Dictionary) -> void:
		steps.append(name)
		print("SCHEDULE_TIME_LIMIT_STEP ",JSON.stringify({"step":name,"detail":detail}))
	host.player.global_position = Vector2(50,0)
	host.inventory[SCROLL] = 3
	check(auto.set_target("deposit","HP 물약","",true,7).ok,"registration")
	return [host,auto,m]

func hunt(m) -> bool:
	m.next_automatic_check_ms = 0
	return m.try_automatic()

func step(m) -> void:
	m.next_schedule_step_ms = 0
	m.tick()

## `seconds` of hunting, one existing-clock second per tick.
func elapse(host, m, seconds: int) -> void:
	for _i: int in range(seconds):
		host.now += 1
		m._time_tick()

func time_loop() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	var definitions: Dictionary = m.schedule_definitions()
	check(definitions.time.ok and definitions.time.unit == "minute" and SCHEDULE.category_limit(definitions,11) == 1800,"fixture limits: unit from text")
	m.schedule_definitions_override.time.categories[11].seconds = 30
	m.schedule_definitions_override.time.categories[1].seconds = 60
	check(m.enable_schedule(true,true).ok,"schedule enabled")
	m.schedule_hunt_started(11)
	check(int(m.schedule_settings().hunt_category) == 11 and m.schedule_time_left(m.schedule_definitions()) == 30,"스케줄 시작 sets the category; full time left")
	# AUTO off: nothing counts.
	elapse(host,m,5)
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 0,"AUTO off: no hunting time counted")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	m._time_tick()
	elapse(host,m,20)
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 20,"20 s hunted")
	# A gap longer than the bound (suspended app) is not counted.
	host.now += 60;m._time_tick()
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 20,"a long gap is not hunting time")
	# A clock moved backwards adds nothing.
	host.now -= 100;m._time_tick();m._time_tick()
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 20,"a clock moved back adds nothing")
	host.now += 100;m._time_tick()
	elapse(host,m,9)
	check(not hunt(m) and m.schedule_settings().phase == "idle" and host.consumable_service.calls == 0,"time left: hunting continues")
	# Save/reload keeps the counted time (the held settings go with every save).
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(auto.state))
	check(AUTO.valid(reloaded),"saved schedule with hunting time is valid")
	auto.restore(reloaded)
	check(int(m.schedule_settings().hunt_category) == 11 and SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 29,"reload keeps the category and 29 s")
	m.mode_changed(true)
	m._time_tick()
	elapse(host,m,1)
	check(m.schedule_time_left(m.schedule_definitions()) == 0,"time used up")
	check(not m.schedule_category_start(11).ok and m.schedule_category_start(11).reason == "fixture "+SCHEDULE.RETURN_TIME_EXPIRED,"no 스케줄 시작 in a category with no time left (original report text)")
	check(m.schedule_category_start(1).ok,"another category still starts")
	steps.clear()
	check(hunt(m),"ReturnByTimeExpired fires")
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_TIME_EXPIRED and host.inventory[SCROLL] == 2 and host.in_town,"the same scroll return route, report ReturnByTimeExpired")
	check(host.hud.messages.has("fixture "+SCHEDULE.RETURN_TIME_EXPIRED),"original report text shown")
	elapse(host,m,5)
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 30,"no time counted in town")
	step(m);step(m)
	schedule = m.schedule_settings()
	check(steps == ["return","deposit","sell","time_expired_end"],"return → town steps → end: "+str(steps))
	check(host.reenter_calls.is_empty() and host.in_town and not host.player.auto_enabled,"no re-entry; AUTO off in town")
	check(schedule.phase == "idle" and int(schedule.completed_run_id) == int(schedule.run_id) and int(schedule.hunt_category) == 0 and schedule.record.is_empty(),"run completed; category cleared")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(not hunt(m) and host.consumable_service.calls == 1,"AUTO again in town: no second return")
	# The 05:00 reset: the next game day has the full time again.
	var day: int = m.schedule_day()
	host.now += 86400
	check(m.schedule_day() == day+1 and m.schedule_category_start(11).ok and SCHEDULE.time_left(m.schedule_settings(),m.schedule_definitions(),m.schedule_day(),11) == 30,"next day: full time again")
	m.schedule_hunt_started(11)
	m._time_tick();elapse(host,m,3)
	check(m.schedule_settings().time_day == day+1 and m.schedule_settings().time_used == {"11":3},"the new day's map starts over")
	host.free()

## A full-bag return while the time runs out: the town steps run and the
## run ends in town (no re-entry into a category with no time left).
func other_return_ends_when_time_is_out() -> void:
	var made: Array = setup();var host = made[0];var m = made[2]
	m.schedule_definitions_override.time.categories[11].seconds = 30
	check(m.enable_schedule(true,true).ok,"enabled")
	m.schedule_hunt_started(11)
	host.player.set_auto_enabled(true);m.mode_changed(true)
	m._time_tick();elapse(host,m,10)
	host.inventory["loot a"] = 1;host.inventory["loot b"] = 1
	steps.clear()
	check(hunt(m) and m.schedule_settings().report == SCHEDULE.RETURN_FULL,"full bag returns first")
	var schedule: Dictionary = m.schedule_settings()
	m._schedule_in_memory(SCHEDULE.add_time(schedule,11,m.schedule_day(),20))
	step(m);step(m)
	check(steps == ["return","deposit","sell","time_expired_end"] and host.reenter_calls.is_empty(),"time out while in town: ends without re-entry "+str(steps))
	check(m.schedule_settings().report == SCHEDULE.RETURN_TIME_EXPIRED and host.hud.messages.has("fixture "+SCHEDULE.RETURN_TIME_EXPIRED),"ends with the ReturnByTimeExpired text")
	# A cancel ends the schedule: its category stops counting.
	m.schedule_hunt_started(1)
	check(int(m.schedule_settings().hunt_category) == 1,"category 1 started")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.inventory.erase(SCROLL)
	host.inventory["loot a"] = 1;host.inventory["loot b"] = 1;host.inventory["loot c"] = 1
	check(hunt(m) and m.schedule_settings().report == SCHEDULE.CANCEL_LACK_COST and int(m.schedule_settings().hunt_category) == 0,"cancel clears the category")
	host.free()

func unresolved_unit_never_returns() -> void:
	var made: Array = setup(false);var host = made[0];var m = made[2]
	check(not SCHEDULE.feature(m.schedule_definitions(),"time"),"unit 미해석: time feature off")
	var full: Dictionary = definitions()
	check(SCHEDULE.feature(full,"time"),"time feature on with its report row and resolved limits")
	var partial: Dictionary = full.duplicate(true)
	partial.reports.erase(SCHEDULE.RETURN_TIME_EXPIRED)
	check(not SCHEDULE.feature(partial,"time"),"time feature off without the ReturnByTimeExpired report row")
	check(m.enable_schedule(true,true).ok,"enabled")
	m.schedule_hunt_started(11)
	host.player.set_auto_enabled(true);m.mode_changed(true)
	m._time_tick();elapse(host,m,9)
	check(SCHEDULE.time_used(m.schedule_settings(),11,m.schedule_day()) == 9 and m.schedule_time_left(m.schedule_definitions()) == -1,"time is counted but no limit applies")
	check(not hunt(m) and host.consumable_service.calls == 0 and m.schedule_category_start(11).ok,"no time return and no start refusal while 미해석")
	host.free()

## Original definitions installed: print the rows and the unit decision.
func pack_section() -> void:
	if SOURCE.not_installed() or SOURCE.identity().is_empty():
		print("SCHEDULE_TIME_LIMIT_PACK SKIPPED: 원본 정의 미설치 (합성 부분만 실행)")
		return
	pack = true
	var categories: Array[Dictionary] = SOURCE.rows(SCHEDULE.CATEGORY_TABLE)
	for row: Dictionary in categories:
		var desc: int = int(row.get("DescID",0))
		print("SCHEDULE_TIME_LIMIT_CATEGORY ",JSON.stringify({"ID":row.get("ID"),"Name":row.get("Name"),"CategorylimitTime":row.get(SCHEDULE.LIMIT_FIELD),"IsWorking":row.get("IsWorking"),"AutoRegisterTime":row.get("AutoRegisterTime"),"DescID":desc,"desc":str(SOURCE.row(SCHEDULE.DESC_TABLE,desc).get("Description","")) if desc > 0 else ""}))
	check(not categories.is_empty() and categories[0].has(SCHEDULE.LIMIT_FIELD),"original AutoScheduleCategory rows carry CategorylimitTime")
	var reports: Dictionary = SCHEDULE.report_rows()
	var report: Dictionary = reports.get(SCHEDULE.RETURN_TIME_EXPIRED,{})
	print("SCHEDULE_TIME_LIMIT_REPORT ",JSON.stringify(report))
	check(not report.is_empty() and str(report.get("source","")) != "Name","ReturnByTimeExpired resolves to an original DescData text")
	var texts: Array = SCHEDULE.schedule_texts()
	var timed: Array = []
	var reset: Array = []
	for entry: Array in texts:
		var text: String = str(entry[1])
		if not SCHEDULE.text_minutes(text).is_empty() or "시간" in text: timed.append(entry)
		if "초기화" in text or "05" in text or "5시" in text: reset.append(entry)
	print("SCHEDULE_TIME_LIMIT_TEXTS ",JSON.stringify({"schedule_rows":texts.size(),"with_time":timed}))
	print("SCHEDULE_TIME_LIMIT_RESET_TEXT ",JSON.stringify(reset))
	var limits: Dictionary = SCHEDULE.time_limits(reports)
	print("SCHEDULE_TIME_LIMIT_UNIT ",JSON.stringify({"ok":limits.ok,"unit":limits.unit,"unit_source":limits.unit_source,"reason":limits.reason,"evidence":limits.evidence}))
	# The pin must stay backed by the original hunt tab: Field's limit under
	# the pinned unit is a duration an original schedule text states.
	var stated: Dictionary = {}
	for entry: Dictionary in limits.get("evidence",[]):
		for value: int in entry.minutes: stated[value] = true
	var field: Dictionary = {}
	for row: Dictionary in limits.get("categories",{}).values():
		if str(row.get("name","")) == "Field": field = row
	check(limits.ok and limits.unit == SCHEDULE.PINNED_LIMIT_UNIT and not field.is_empty() and int(field.get("seconds",-1)) > 0 \
			and stated.has(int(field.seconds)/60),"the pinned unit puts Field's original limit on a stated duration: "+JSON.stringify(field))
	var definitions: Dictionary = SCHEDULE.read_definitions()
	print("SCHEDULE_TIME_LIMIT_FEATURE ",JSON.stringify({"definitions_ok":definitions.get("ok",false),"time":SCHEDULE.feature(definitions,"time"),"limits":limits.categories.values()}))
