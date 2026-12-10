extends SceneTree
## Automatic inventory maintenance without a usable local route (no pack needed).
## Coordinator option (b), interim pending original auto-return evidence: the
## original 523 maps have no local portal (aden_world portal_count 0), so the
## automatic route must be refused there with "이동 경로 없음" while manual
## registration/transactions and the saved policy stay intact. Host fixtures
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
	var NO_ROUTE: String = MAINTENANCE.NO_ROUTE_MESSAGE
	check(NO_ROUTE == "이동 경로 없음","no-route text is one constant")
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
	# Fixture portal: behaviour with a usable route is unchanged.
	check(m.route_available(),"fixture portal passes contract and safe walk")
	check(m.arm("approved",true,true,120,false,{"setup":true,"resume_auto":true}).ok and m.automatic_enabled() and not m.settings().armed,"usable route: automatic policy is stored")
	var saved_policy: Dictionary = auto.state.duplicate(true)
	# Forced empty portal list (the original 523 map case).
	host.field_map.data.portal = []
	check(not m.route_available() and m.portals().is_empty(),"empty portal list has no route")
	var before: String = host.snapshot(auto)
	var writes: int = host.writes
	var refused: Dictionary = m.arm("approved",true,true,120,false,{"setup":true,"resume_auto":false})
	check(not refused.ok and refused.reason == NO_ROUTE and host.snapshot(auto) == before and host.writes == writes,"automatic setup refused before any save")
	refused = m.arm("approved",true,true,120,false,{"run":true})
	check(not refused.ok and refused.reason == NO_ROUTE and host.snapshot(auto) == before and host.writes == writes,"automatic run refused before any save")
	host.player.set_auto_enabled(true);m.mode_changed(true);m.next_automatic_check_ms = 0
	check(not m.try_automatic(),"hunting consumer does not start")
	check(m.paused and m.status == NO_ROUTE and host.hud.messages.has(NO_ROUTE),"player is told the no-route message through the existing pause/message path")
	check(not m.settings().armed and m.automatic_enabled() and int(m.settings().automatic.last_started_day) == -1 and host.snapshot(auto) == before and host.writes == writes,"no arming, no day reservation, inventory/gold/warehouse/settings unchanged")
	check(host.player.auto_enabled and host.player.click_path.is_empty(),"AUTO hunting mode kept and no walk started")
	var shown: int = host.hud.messages.size()
	m.next_automatic_check_ms = 0
	check(not m.try_automatic() and host.hud.messages.size() == shown and host.snapshot(auto) == before,"repeated hunting frames stay refused without message spam")
	# Saved policy survives reload on a no-route map and still cannot run.
	auto.restore(JSON.parse_string(JSON.stringify(saved_policy)))
	check(AUTO.valid(auto.state) and m.automatic_enabled() and m.reconnect_wait and not m.settings().armed,"saved automatic policy loads and is kept")
	m.mode_changed(true);m.next_automatic_check_ms = 0
	check(not m.try_automatic() and m.status == NO_ROUTE and not m.settings().armed and host.writes == writes,"reloaded policy cannot run without a route")
	# Portal present but rejected by the existing contract/walk checks.
	host.field_map.data.portal = fixture_portals.duplicate(true)
	host.field_map.set_meta("source_map84",false)
	check(not m.route_available(),"portal failing the existing contract is not a route")
	host.field_map.set_meta("source_map84",true)
	host.blocked_route = true
	check(not m.route_available(),"portal without an authoritative walk path is not a route")
	host.blocked_route = false
	host.field_map.data.portal.append({"id":"crossing","position":[25,0],"radius":10})
	check(not m.route_available(),"path crossing another portal is not a route")
	host.field_map.data.portal.pop_back()
	host.player.global_position = Vector2(3,0)
	check(m.route_available(),"standing inside the portal radius needs no walk")
	host.player.global_position = Vector2(50,0)
	# Manual transaction still works without a route.
	host.field_map.data.portal = []
	var deposit: Dictionary = auto.execute("deposit",auto._stamp("deposit"))
	check(deposit.get("ok",false) and host.inventory["HP 물약"] == 7 and host.warehouse.stacks["HP 물약"] == 243,"manual deposit works without a route")
	check(auto.set_target("sell","HP 물약","",true,3).ok,"manual registration works without a route")
	var sale: Dictionary = auto.execute("sell",auto._stamp("sell"))
	check(sale.get("ok",false) and host.inventory["HP 물약"] == 3 and host.gold >= 10000,"manual sale works without a route")
	# Route back: unchanged existing behaviour.
	host.field_map.data.portal = fixture_portals.duplicate(true)
	host.inventory["HP 물약"] = 250
	host.now += 86400
	m.paused = false
	check(m.arm("approved",true,true,120,false,{"setup":true,"resume_auto":true}).ok,"route restored: automatic policy can be configured again")
	host.player.set_auto_enabled(true);m.mode_changed(true);m.next_automatic_check_ms = 0
	check(m.try_automatic() and m.settings().armed and not host.player.click_path.is_empty() and int(m.settings().automatic.last_started_day) == DAY.korean_daily_key(host.now),"route restored: hunting consumer starts the existing walk as before")
	host.free()
	print("INVENTORY_MAINTENANCE_NO_ROUTE: %d checks, %d failures" % [checks,failures.size()])
	print("INVENTORY_MAINTENANCE_NO_ROUTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
