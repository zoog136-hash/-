extends SceneTree
## Original 523 스케줄 return route state machine (phase (a)-1), no pack needed.
## Host fixtures and SYNTHETIC definitions only (not the original values): this
## proves the step order and stops, not the original tables or maps.
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const EXEC = preload("res://tests/inventory_automatic_execution_test.gd")
const BASE = preload("res://tests/inventory_maintenance_test.gd")
const SCROLL: String = "fixture return scroll"
var checks: int = 0
var failures: Array[String] = []
var steps: Array[String] = []

class RecordingHud extends BASE.Hud:
	var messages: Array[String] = []
	func show_message(text: String) -> void: messages.append(text)

class Scrolls extends RefCounted:
	var host
	var calls: int = 0
	var refuse: String = ""
	func use_owned_native_return(key: String) -> Dictionary:
		calls += 1
		if not refuse.is_empty(): return {"ok":false,"reason":refuse}
		var inventory: Dictionary = host.inventory.duplicate(true)
		inventory[key] = int(inventory[key])-1
		if inventory[key] == 0: inventory.erase(key)
		if host._save_game(true,{"inventory":inventory}) != OK: return {"ok":false,"reason":"save"}
		host.inventory = inventory
		host.player.global_position = host.town
		host.in_town = true
		host.player.set_auto_enabled(false)
		return {"ok":true,"saved":true,"consumed":1,"message":"fixture town"}

class Host extends EXEC.Host:
	var consumable_service = Scrolls.new()
	var town: Vector2 = Vector2(900,900)
	var in_town: bool = false
	var weight: int = 0
	var capacity: int = 1000
	var reenter_calls: Array = []
	var refuse_reentry: String = ""
	func _init() -> void:
		super._init()
		consumable_service.host = self
	func _carrying_capacity() -> int: return capacity
	func _inventory_total_weight() -> int: return weight
	func auto_schedule_position() -> Dictionary:
		return {"kind":"map","map_id":str(active_map_id),"position":[player.global_position.x,player.global_position.y]}
	func auto_schedule_reenter(record: Dictionary) -> Dictionary:
		reenter_calls.append(record.duplicate(true))
		if not refuse_reentry.is_empty(): return {"ok":false,"reason":refuse_reentry}
		player.global_position = Vector2(float(record.position[0]),float(record.position[1]))
		in_town = false
		return {"ok":true,"saved":true}

## The fixture scroll stack stands in for the original Normal stack lookup.
class Maintenance extends MAINTENANCE:
	func schedule_scroll_key(_id: int) -> String:
		return SCROLL if int(world.inventory.get(SCROLL,0)) > 0 else ""

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("SCHEDULE_RETURN_FAIL: "+label)

func definitions() -> Dictionary:
	var reports: Dictionary = {}
	for name: String in SCHEDULE.REPORTS: reports[name] = {"id":0,"name":name,"text":"fixture "+name}
	# Synthetic numbers, deliberately not the original ones.
	return {"ok":true,"scroll_id":9001,"limit_level":30,"slot_capacity":4,"reports":reports}

func _initialize() -> void: call_deferred("run")

func setup() -> Array:
	var host := Host.new()
	host.hud.free();host.hud = RecordingHud.new()
	root.add_child(host)
	var auto = AUTO.new();auto.configure(host)
	auto.source_rules.document = {}
	var m = Maintenance.new();m.configure(auto);auto.maintenance = m
	m.test_unix_time = func() -> int: return host.now
	m.schedule_definitions_override = definitions()
	m.schedule_step_listener = func(name: String, detail: Dictionary) -> void:
		steps.append(name)
		print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":name,"detail":detail}))
	host.player.global_position = Vector2(50,0)
	host.inventory[SCROLL] = 3
	check(auto.set_target("deposit","HP 물약","",true,7).ok and auto.set_target("sell","HP 물약","",true,2).ok,"registration")
	return [host,auto,m]

func fill(host) -> void:
	host.inventory["loot a"] = 1;host.inventory["loot b"] = 1

func hunt(m) -> bool:
	m.next_automatic_check_ms = 0
	return m.try_automatic()

func step(m) -> void:
	m.next_schedule_step_ms = 0
	m.tick()

func run() -> void:
	full_loop()
	missing_scroll()
	below_limit()
	overweight()
	user_stop_and_restore()
	save_compatibility()
	print("SCHEDULE_RETURN: %d checks, %d failures" % [checks,failures.size()])
	print("SCHEDULE_RETURN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func full_loop() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	m.arm("approved",true,true,120,false,{"setup":true,"resume_auto":true})
	check(m.automatic_enabled(),"legacy portal policy configured first")
	check(m.enable_schedule(true,true).ok and m.schedule_enabled() and not m.automatic_enabled(),"schedule enabled replaces the portal policy")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	var before: String = host.snapshot(auto)
	check(not hunt(m) and host.snapshot(auto) == before and host.consumable_service.calls == 0,"bag not full: hunting continues, nothing used")
	host.inventory["loot a"] = 1
	check(not hunt(m) and host.consumable_service.calls == 0,"one slot short: no return")
	fill(host)
	steps.clear()
	var gold: int = host.gold
	check(hunt(m),"ReturnByFullInventory fires on a full bag")
	var schedule: Dictionary = m.schedule_settings()
	check(host.inventory[SCROLL] == 2 and host.consumable_service.calls == 1 and host.in_town,"return scroll count -1 and town arrival")
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_FULL and schedule.record.kind == "map" and schedule.record.position == [50.0,0.0] and int(schedule.run_id) == 1,"hunting position recorded with the report type")
	check(not host.player.auto_enabled and host.hud.messages.has("fixture "+SCHEDULE.RETURN_FULL),"AUTO off in town and report text shown")
	check(hunt(m) and host.consumable_service.calls == 1,"hunting frames during the run never use a second scroll")
	step(m)
	check(m.schedule_settings().phase == "stocked" and host.inventory["HP 물약"] == 2 and host.warehouse.stacks["HP 물약"] == 243 and host.gold == gold+200,"deposit then sale through the existing transaction")
	check(host.in_town and host.reenter_calls.is_empty(),"town steps need no NPC walk and do not move")
	step(m)
	schedule = m.schedule_settings()
	check(host.reenter_calls.size() == 1 and host.player.global_position == Vector2(50,0) and not host.in_town,"re-entry at the recorded position")
	check(schedule.phase == "idle" and int(schedule.completed_run_id) == 1 and schedule.record.is_empty() and host.player.auto_enabled,"run completed and AUTO resumed")
	check(steps == ["return","deposit","sell","reenter","resume"],"step order return → deposit → sell → re-enter → resume: "+str(steps))
	host.inventory.erase("loot a");host.inventory.erase("loot b")
	check(not hunt(m) and host.consumable_service.calls == 1,"no duplicate run right after completion")
	# A refused scroll use (e.g. a no-return area) stops with its own reason.
	host.inventory["HP 물약"] = 250;fill(host)
	host.consumable_service.refuse = "fixture area refusal"
	check(hunt(m) and m.schedule_settings().phase == "idle" and not host.player.auto_enabled and host.inventory[SCROLL] == 2 and "fixture area refusal" in m.schedule_machine.status,"refused scroll keeps scroll and stops")
	host.free()

func missing_scroll() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.inventory.erase(SCROLL);fill(host);host.inventory["loot c"] = 1
	var before: String = JSON.stringify([host.inventory,host.warehouse.snapshot(),host.gold])
	check(hunt(m),"full bag without a scroll acts")
	check(host.consumable_service.calls == 0 and m.schedule_settings().phase == "idle" and JSON.stringify([host.inventory,host.warehouse.snapshot(),host.gold]) == before,"no scroll: nothing used or moved")
	check(m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_LACK_COST and host.hud.messages.has("fixture "+SCHEDULE.CANCEL_LACK_COST) and not host.player.auto_enabled,"CancelByLackCost text and schedule stop")
	var shown: int = host.hud.messages.size()
	check(not hunt(m) and host.hud.messages.size() == shown,"stopped schedule does not repeat")
	host.free()

func below_limit() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	host.level = 29
	var available: Dictionary = m.schedule_availability()
	check(not available.ok and "30" in str(available.reason),"below the limit level the route is unavailable")
	var refused: Dictionary = m.enable_schedule(true,true)
	check(not refused.ok and not m.schedule_enabled(),"enabling is refused below the limit")
	host.level = 35
	check(m.enable_schedule(true,true).ok,"enabled at the limit")
	host.level = 29
	host.player.set_auto_enabled(true);m.mode_changed(true);fill(host)
	check(not hunt(m) and host.consumable_service.calls == 0 and m.schedule_machine.paused and "30" in m.schedule_machine.status and host.player.auto_enabled,"saved schedule below the limit: unavailable message, nothing used, AUTO kept")
	m.schedule_definitions_override = {"ok":false,"reason":"fixture tables missing"}
	check(not m.schedule_availability().ok and m.schedule_availability().reason == "fixture tables missing","missing original tables: unavailable")
	host.free()

func overweight() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.weight = 1000
	check(hunt(m) and host.consumable_service.calls == 0 and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_OVER_WEIGHT and not host.player.auto_enabled,"overweight: CancelByOverWeight, no return")
	host.free()

func user_stop_and_restore() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true);fill(host)
	check(hunt(m) and m.schedule_settings().phase == "returned","run started")
	# Reload mid-run: the record survives and waits for AUTO.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(auto.state))
	auto.restore(saved)
	check(m.schedule_settings().phase == "returned" and m.schedule_machine.paused and m.reconnect_wait,"mid-run save loads paused")
	step(m)
	check(m.schedule_settings().phase == "returned","paused run does not advance")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	step(m)
	check(m.schedule_settings().phase == "stocked","AUTO on resumes the saved run")
	host.player.set_auto_enabled(false);m.mode_changed(false)
	check(m.schedule_settings().phase == "idle" and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_USER_INPUT and host.reenter_calls.is_empty(),"AUTO off during a run: CancelByUserInput")
	check(m.disable_schedule().ok and not m.schedule_enabled(),"disable")
	host.free()

func save_compatibility() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	var old: Dictionary = auto.state.duplicate(true)
	old["maintenance"] = m.fresh()
	check(AUTO.valid(old),"save without schedule field loads")
	auto.restore(JSON.parse_string(JSON.stringify(old)))
	check(not m.schedule_enabled() and m.schedule_settings().phase == "idle","old save: schedule disabled")
	check(m.enable_schedule(true,false).ok and AUTO.valid(JSON.parse_string(JSON.stringify(auto.state))),"saved schedule round-trips")
	for bad: Dictionary in [{"phase":"walking"},{"run_id":-1},{"mode":"other"},{"phase":"returned","record":{}},{"record":{"kind":"source","land_id":4,"cell":[1]}}]:
		var broken: Dictionary = auto.state.duplicate(true)
		broken.maintenance.schedule.merge(bad,true)
		check(not AUTO.valid(broken),"invalid schedule rejected "+JSON.stringify(bad))
	host.free()
