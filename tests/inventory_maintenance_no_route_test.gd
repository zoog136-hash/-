extends SceneTree
## Automatic inventory maintenance without a local portal route (no pack
## needed). #1627 refused the TWILIGHT automatic portal policy with "이동 경로
## 없음" where no portal passed the contract (the original 523 maps have no
## local portal: aden_world portal_count 0). Phase (a)-2 (coordinator-approved
## 2026-12-10) removed that portal route and its once-per-game-day trigger
## entirely: the original 523 스케줄 return route is the only automatic
## maintenance. This test proves the portal route no longer exists with or
## without portals, saved policies load and are dropped, and the manual
## registration/transactions and manual portal run stay intact. Host fixtures
## only; this is not a native-map or original-resource proof.
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const EXEC = preload("res://tests/inventory_automatic_execution_test.gd")
const BASE = preload("res://tests/inventory_maintenance_test.gd")
const DAY = preload("res://scripts/quests/quest_service.gd")
var checks: int = 0
var failures: Array[String] = []
class RecordingHud extends BASE.Hud:
	var messages: Array[String] = []
	func show_message(text: String) -> void: messages.append(text)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("MAINTENANCE_NO_ROUTE_FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	check(not (load("res://scripts/warehouse/inventory_maintenance.gd") as Script).get_script_constant_map().has("NO_ROUTE_MESSAGE"),"the no-route fallback message is gone with its route")
	var host = EXEC.Host.new()
	host.hud.free();host.hud = RecordingHud.new()
	root.add_child(host)
	var auto = AUTO.new();auto.configure(host)
	auto.source_rules.document = {}
	var m = auto.maintenance
	m.test_unix_time = func() -> int: return host.now
	host.player.global_position = Vector2(50,0)
	check(auto.set_target("deposit","HP 물약","",true,7).ok and auto.set_target("sell","HP 물약","",true,2).ok,"manual registration")
	var fixture_portals: Array = host.field_map.data.portal.duplicate(true)
	check(not m.has_method("route_available") and not m.has_method("disable_automatic") and EXEC.arm_arguments(m) == 5,"automatic portal route API removed")
	# With a usable fixture portal and without one, AUTO hunting starts nothing.
	for portals: Array in [fixture_portals.duplicate(true),[]]:
		host.field_map.data.portal = portals
		var before: String = host.snapshot(auto)
		var writes: int = host.writes
		var shown: int = host.hud.messages.size()
		host.player.set_auto_enabled(true);m.mode_changed(true)
		for _i: int in range(2):
			m.next_automatic_check_ms = 0
			check(not m.try_automatic(),"hunting consumer does not start (portals %d)" % portals.size())
		check(not m.settings().armed and not m.automatic_enabled() and host.snapshot(auto) == before and host.writes == writes,"no arming, no day reservation, inventory/gold/warehouse/settings unchanged (portals %d)" % portals.size())
		check(host.player.auto_enabled and host.player.click_path.is_empty() and host.hud.messages.size() == shown and not m.paused,"AUTO hunting kept, no walk, no message, nothing paused (portals %d)" % portals.size())
	# A policy saved on a map that had a portal loads, is dropped and never runs.
	host.field_map.data.portal = []
	var saved_policy: Dictionary = auto.state.duplicate(true)
	var order: Dictionary = m.fresh()
	order.merge({"map_id":"saved_portal_map","portal_id":"saved_portal","revision":1,"rules_sha":auto.source_rules.fingerprint(),"automatic":EXEC.legacy_policy(m,auto.state,DAY.korean_daily_key(host.now))},true)
	saved_policy["maintenance"] = order
	auto.restore(JSON.parse_string(JSON.stringify(saved_policy)))
	check(AUTO.valid(auto.state) and not auto.state.maintenance.has("automatic") and str(m.settings().portal_id) == "saved_portal" and not m.reconnect_wait,"saved automatic policy loads; only its automatic field is dropped")
	m.mode_changed(true);m.next_automatic_check_ms = 0
	var writes_after: int = host.writes
	check(not m.try_automatic() and not m.settings().armed and host.writes == writes_after,"reloaded policy cannot run")
	# The manual portal run keeps its own existing contract checks.
	host.field_map.data.portal = fixture_portals.duplicate(true)
	host.field_map.set_meta("source_map84",false)
	check(m.portals().is_empty() and not m.arm("approved",true,true,120,false).ok,"portal failing the existing contract cannot be armed manually")
	host.field_map.set_meta("source_map84",true)
	host.blocked_route = true
	check(not m.arm("approved",true,true,120,false).ok,"portal without an authoritative walk path cannot be armed manually")
	host.blocked_route = false
	host.field_map.data.portal.append({"id":"crossing","position":[25,0],"radius":10})
	check(not m.arm("approved",true,true,120,false).ok,"path crossing another portal cannot be armed manually")
	host.field_map.data.portal.pop_back()
	# Manual transaction still works without a portal.
	host.field_map.data.portal = []
	var deposit: Dictionary = auto.execute("deposit",auto._stamp("deposit"))
	check(deposit.get("ok",false) and host.inventory["HP 물약"] == 7 and host.warehouse.stacks["HP 물약"] == 243,"manual deposit works without a route")
	check(auto.set_target("sell","HP 물약","",true,3).ok,"manual registration works without a route")
	var sale: Dictionary = auto.execute("sell",auto._stamp("sell"))
	check(sale.get("ok",false) and host.inventory["HP 물약"] == 3 and host.gold >= 10000,"manual sale works without a route")
	# Manual portal run where a portal exists: unchanged existing behaviour.
	host.field_map.data.portal = fixture_portals.duplicate(true)
	host.inventory["HP 물약"] = 250
	host.player.set_auto_enabled(false);m.mode_changed(false)
	check(m.arm("approved",true,true,120).ok and m.settings().armed and not host.player.click_path.is_empty(),"manual arm still starts the existing walk")
	host.free()
	print("INVENTORY_MAINTENANCE_NO_ROUTE: %d checks, %d failures" % [checks,failures.size()])
	print("INVENTORY_MAINTENANCE_NO_ROUTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
