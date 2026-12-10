extends SceneTree
## The TWILIGHT automatic portal policy ("AUTO 중 게임 날짜당 1회 정비",
## `twilight_existing_auto_day_once_v1`) was removed 2026-12-10 (coordinator-
## approved, schedule phase (a)-2): the original 523 스케줄 return route
## (schedule_return_test) is the only automatic maintenance. This test now
## proves that the portal route no longer exists, that saves carrying the old
## policy still load (the field is ignored and dropped) and that the manual
## one-shot portal maintenance is unchanged. Host fixtures only.
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const BASE = preload("res://tests/inventory_maintenance_test.gd")
const DAY = preload("res://scripts/quests/quest_service.gd")
var checks: int = 0
var failures: Array[String] = []
class Player extends BASE.Player:
	var auto_enabled: bool = false
	var manual: bool = false
	func set_auto_enabled(enabled: bool) -> void: auto_enabled = enabled
	func has_manual_movement() -> bool: return manual
class Host extends BASE.Host:
	var writes: int = 0
	func _init() -> void:
		player.free()
		player = Player.new()
		now = 2000000000
	func _save_game(quiet: bool,override: Dictionary = {}) -> Error:
		writes += 1
		return super._save_game(quiet,override)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("AUTOMATIC_EXEC_FAIL: "+label)
func _initialize() -> void: call_deferred("run")

## A well-formed policy exactly as the removed code saved it.
static func legacy_policy(m, state: Dictionary, today: int) -> Dictionary:
	return {"mode":"twilight_existing_auto_day_once_v1","enabled":true,"resume_auto":true,"scope":m._scope(state),"configured_day":today,"last_started_day":-1,"last_completed_day":-1,"run_day":-1}

static func arm_arguments(m) -> int:
	for method: Dictionary in m.get_method_list():
		if method.name == "arm": return method.args.size()
	return -1

func run() -> void:
	var host := Host.new();root.add_child(host)
	var auto = AUTO.new();auto.configure(host)
	var m = auto.maintenance
	m.test_unix_time = func() -> int: return host.now
	host.player.global_position = Vector2(50,0)
	check(auto.set_target("deposit","HP 물약","",true,7).ok and auto.set_target("sell","HP 물약","",true,2).ok,"existing explicit target and retention settings")
	auto.state["native_prices"] = {"117173":123}
	# The route itself is gone.
	for name: String in ["route_available","disable_automatic","_enable_automatic","valid_automatic"]:
		check(not m.has_method(name),"removed automatic portal route API: "+name)
	check(not (load("res://scripts/warehouse/inventory_maintenance.gd") as Script).get_script_constant_map().has("NO_ROUTE_MESSAGE"),"removed no-route fallback constant")
	check(arm_arguments(m) == 5,"manual arm takes no automatic setup/run options")
	check(not m.automatic_enabled(),"no automatic portal policy is ever enabled")
	# AUTO hunting frames never arm, walk or trade through a portal.
	var before: String = host.snapshot(auto)
	var writes: int = host.writes
	host.player.set_auto_enabled(true);m.mode_changed(true)
	for _i: int in range(3):
		m.next_automatic_check_ms = 0
		check(not m.try_automatic(),"AUTO hunting frame starts no portal maintenance")
	check(host.snapshot(auto) == before and host.writes == writes and not m.settings().armed and host.player.click_path.is_empty() and host.player.auto_enabled,"hunting frames leave inventory/gold/warehouse/settings unchanged, no walk, AUTO kept")
	# A save carrying the old policy still loads; the field is ignored and dropped.
	var today: int = DAY.korean_daily_key(host.now)
	var legacy: Dictionary = auto.state.duplicate(true)
	var order: Dictionary = m.fresh()
	order.merge({"map_id":"test_map","portal_id":"approved","revision":4,"automatic":legacy_policy(m,auto.state,today)},true)
	legacy["maintenance"] = order
	check(AUTO.valid(JSON.parse_string(JSON.stringify(legacy))),"save with the old automatic policy is valid")
	auto.restore(JSON.parse_string(JSON.stringify(legacy)))
	check(not auto.state.maintenance.has("automatic") and auto.contains("deposit","HP 물약","") and auto.contains("sell","HP 물약",""),"old policy field dropped on load; registrations kept")
	check(not m.automatic_enabled() and not m.reconnect_wait and not m.settings().armed,"loaded old policy is disabled (no reconnect wait, nothing armed)")
	host.player.set_auto_enabled(true);m.mode_changed(true);m.next_automatic_check_ms = 0
	before = host.snapshot(auto)
	check(not m.try_automatic() and host.snapshot(auto) == before and host.player.click_path.is_empty(),"loaded old policy never runs")
	# Old policies of any shape (also ones the removed validator rejected) no
	# longer make the whole automation save invalid.
	var bad_day: Dictionary = legacy_policy(m,auto.state,today)
	bad_day["last_completed_day"] = int(bad_day.last_started_day)+1
	var huge_day: Dictionary = legacy_policy(m,auto.state,today)
	huge_day["configured_day"] = 1e100
	for malformed: Variant in [{"enabled":true},bad_day,huge_day,"text",[]]:
		var loaded: Dictionary = auto.state.duplicate(true)
		loaded.maintenance["automatic"] = malformed
		check(AUTO.valid(loaded),"old automatic metadata of any shape is ignored by validation")
		auto.restore(JSON.parse_string(JSON.stringify(loaded)))
		check(not auto.state.maintenance.has("automatic") and auto.contains("deposit","HP 물약",""),"old automatic metadata dropped on load")
	# Saving never writes the old field again.
	var next: Dictionary = auto.state.duplicate(true)
	next.maintenance["automatic"] = legacy_policy(m,auto.state,today)
	check(auto.save_settings(next,true).ok and not auto.state.maintenance.has("automatic") and not host.saved.get(AUTO.KEY,{}).get("maintenance",{}).has("automatic"),"save_settings drops the old field")
	# The manual one-shot portal maintenance is unchanged.
	host.player.set_auto_enabled(false);m.mode_changed(false)
	host.player.global_position = Vector2.ZERO
	var gold: int = host.gold
	check(m.arm("approved",true,true,120,false).ok and m.settings().armed,"explicit manual arm at the portal")
	var arrived: Dictionary = m.before_portal("approved")
	check(arrived.get("performed",false) and host.inventory["HP 물약"] == 2 and host.warehouse.stacks["HP 물약"] == 243 and host.gold == gold+200,"manual arrival stores then sells exactly once; existing local travel cost zero")
	check(not m.settings().armed and int(m.settings().completed_run_id) == int(m.settings().run_id) and not m.settings().has("automatic"),"manual run token completed; no automatic field written")
	m.after_portal(arrived)
	check(not host.player.auto_enabled,"manual run never switches AUTO on by itself")
	check(not m.before_portal("approved").get("performed",false) and host.gold == gold+200,"completed manual run cannot repeat")
	check(DAY.korean_daily_key(20*3600-1)+1 == DAY.korean_daily_key(20*3600),"same existing Korean05 reset boundary; no new local clock")
	host.free()
	print("INVENTORY_AUTOMATIC_EXECUTION: %d checks, %d failures" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
