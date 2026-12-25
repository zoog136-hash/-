extends SceneTree
## Original 523 스케줄 return route state machine (phases (a)-1 and (a)-2), no
## pack needed.
## Host fixtures and SYNTHETIC definitions only (not the original values): this
## proves the step order and stops, not the original tables or maps.
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const EXEC = preload("res://tests/inventory_automatic_execution_test.gd")
const BASE = preload("res://tests/inventory_maintenance_test.gd")
const SCROLL: String = "fixture return scroll"
const SAVE_REFUSED: String = "이동 저장 실패 · 이전 위치와 소지 상태를 복원합니다"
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
	var refuse_block: String = ""
	func use_owned_native_return(key: String) -> Dictionary:
		calls += 1
		if not refuse.is_empty(): return {"ok":false,"reason":refuse}
		# The owner's own transient movement refusal (scroll kept).
		if not refuse_block.is_empty(): return {"ok":false,"saved":false,"reason":"fixture movement refusal","movement_block":refuse_block}
		var inventory: Dictionary = host.inventory.duplicate(true)
		inventory[key] = int(inventory[key])-1
		if inventory[key] == 0: inventory.erase(key)
		# The existing payment boundary's text for a refused arrival save
		# (current523_map_travel_payment.commit, file unchanged).
		if host._save_game(true,{"inventory":inventory}) != OK: return {"ok":false,"saved":false,"reason":SAVE_REFUSED}
		host.inventory = inventory
		host.player.global_position = host.town
		host.in_town = true
		host.player.set_auto_enabled(false)
		return {"ok":true,"saved":true,"consumed":1,"message":"fixture town"}

## Fixture of the existing death recovery API the schedule host uses
## (free_remaining, pending, state.dead_id, resurrect, active_losses, quote,
## recover). Synthetic counts and costs.
class Death extends RefCounted:
	var host
	var state: Dictionary = {"dead_id":""}
	var pending: Dictionary = {}
	var free: int = 2
	var item_cost: int = 500
	var records: Array = []
	var resurrect_calls: int = 0
	func free_remaining() -> int: return free
	func die(item: bool) -> void:
		var id: String = str(records.size()+1)
		records.append({"id":id,"exp_claimed":false,"item_claimed":not item})
		state.dead_id = id
		host.hp = 0
	func active_losses(kind: String) -> Array:
		var out: Array = []
		for entry: Dictionary in records:
			if not entry[kind+"_claimed"]: out.append(str(entry.id))
		return out
	func quote(id: String, kind: String, mode: String) -> Dictionary:
		if not state.dead_id.is_empty(): return {"ok":false,"message":"fixture dead"}
		if kind == "exp" and (mode != "free" or free <= 0): return {"ok":false,"message":"fixture no free restore"}
		if kind == "item" and (mode != "adena" or host.gold < item_cost): return {"ok":false,"message":"fixture adena short"}
		return {"ok":true,"revision":records.size(),"cost":0 if kind == "exp" else item_cost,"certificate":{}}
	func recover(request: Dictionary) -> Dictionary:
		var quoted: Dictionary = quote(str(request.id),str(request.kind),str(request.mode))
		if not quoted.ok or quoted.cost != request.cost or quoted.revision != request.revision: return {"ok":false,"message":"fixture changed"}
		for entry: Dictionary in records:
			if str(entry.id) == str(request.id): entry[str(request.kind)+"_claimed"] = true
		if request.kind == "exp": free -= 1
		else: host.gold -= item_cost
		return {"ok":true}
	func resurrect() -> Dictionary:
		resurrect_calls += 1
		if state.dead_id.is_empty(): return {"ok":false,"message":"fixture not dead"}
		state.dead_id = ""
		host.hp = 55
		host.player.global_position = host.town
		host.in_town = true
		return {"ok":true,"message":"fixture village"}

## Fixture of the existing NPC merchant purchase API (catalog rows, the
## 잡화상인 classification, quote_merchant, buy_merchant). Synthetic IDs/prices.
class Catalog extends RefCounted:
	var goods: Array = [
		{"ID":500,"ItemClassID":40,"DialogActionTypeID":1,"MerchantsID":88},
		{"ID":502,"ItemClassID":40,"DialogActionTypeID":1,"MerchantsID":77},
		{"ID":501,"ItemClassID":40,"DialogActionTypeID":1,"MerchantsID":77},
		{"ID":510,"ItemClassID":41,"DialogActionTypeID":1,"MerchantsID":77},
		{"ID":520,"ItemClassID":42,"DialogActionTypeID":2,"MerchantsID":77},
		{"ID":530,"ItemClassID":43,"DialogActionTypeID":1,"MerchantsID":77}]
	func available() -> bool: return true
	var scans: int=0
	func rows(table: String) -> Array:
		scans+=1
		return goods if table == "MerchantGoods" else []
class Shop extends RefCounted:
	var host
	var catalog = Catalog.new()
	var price: int = 10
	var bundle: int = 1
	var names: Dictionary = {40:"fixture potion",41:"fixture arrow",43:"fixture food"}
	var bought: Array = []
	# Sales are priced by the original BuyList only (audit #1539: MerchantGoods
	# DialogActionTypeID 2 × ItemClass.Cost × Percentage); the fixture row
	# keeps the earlier unit amount of HP 물약 (BASE.Host class 9001, 40).
	var buy_list = preload("res://tests/buy_list_fixture523.gd").new({9001:40})
	func buy_list_price(item_class_id: int, bless: int = 1) -> Dictionary: return buy_list.buy_list_price(item_class_id, bless)
	func general_store_merchant(id: int) -> bool: return id == 77
	func quote_merchant(id: int, quantity: int = 1, _internal: bool = false) -> Dictionary:
		for row: Dictionary in catalog.goods:
			if int(row.ID) != id: continue
			if int(row.DialogActionTypeID) != 1: return {"ok":false,"reason":"NPC 원본 판매 동작 조건 미충족"}
			if host.gold < price*quantity: return {"ok":false,"reason":"NPC 구매 재화 부족"}
			return {"ok":true,"name":names[int(row.ItemClassID)],"offer_id":id,"quantity":quantity,"goods":[{"amount":bundle*quantity}],"source_reference":{"goods":row}}
		return {"ok":false,"reason":"fixture no offer"}
	func buy_merchant(id: int, quantity: int = 1, _delivery: int = 0) -> Dictionary:
		var quoted: Dictionary = quote_merchant(id,quantity)
		if not quoted.ok: return quoted
		var inventory: Dictionary = host.inventory.duplicate(true)
		inventory[quoted.name] = int(inventory.get(quoted.name,0))+quantity*bundle
		if host._save_game(true,{"inventory":inventory,"gold":host.gold-price*quantity}) != OK: return {"ok":false,"reason":"fixture save"}
		host.inventory = inventory
		host.gold -= price*quantity
		bought.append([id,quantity])
		return {"ok":true,"reason":"구매 완료 · 가방에 넣었습니다"}

class Host extends EXEC.Host:
	var consumable_service = Scrolls.new()
	var death_recovery = Death.new()
	var max_hp_value: int = 100
	var town: Vector2 = Vector2(900,900)
	var in_town: bool = false
	var weight: int = 0
	var capacity: int = 1000
	var reenter_calls: Array = []
	var refuse_reentry: String = ""
	var block: String = ""
	## Fixture of the receipted physical records (name -> remaining) and of the
	## ownership proof current523_native_stack runs on every save that stages
	## the bag: a bag count below its physical remaining is refused
	## ("원본 물리 잔량보다 소지 수량이 적습니다"). Saves that stage no bag pass,
	## as the real proof's revision shortcut lets them.
	var physical: Dictionary = {}
	func _save_game(quiet: bool,override: Dictionary = {}) -> Error:
		if override.has("inventory"):
			for name: String in physical:
				if int(override.inventory.get(name,0)) < int(physical[name]): return ERR_INVALID_DATA
		return super._save_game(quiet,override)
	func _init() -> void:
		super._init()
		consumable_service.host = self
		death_recovery.host = self
		source_shop = Shop.new()
		source_shop.host = self
	func _effective_max_hp() -> int: return max_hp_value
	func _carrying_capacity() -> int: return capacity
	func _inventory_total_weight() -> int: return weight
	func auto_schedule_return_block() -> String: return block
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

## Fixture DescData (synthetic IDs and texts, not the original rows).
var fixture_desc: Dictionary = {}
func describe(id: int) -> String: return str(fixture_desc.get(id,""))

## Fixture AutoScheduleReportType rows: Message/Desc hold DescData IDs, as the
## original columns do; the texts resolve through the fixture DescData.
func definitions() -> Dictionary:
	var rows: Array = []
	var id: int = 700
	for name: String in SCHEDULE.REPORTS:
		id += 1
		fixture_desc[9000+id] = "fixture "+name
		fixture_desc[8000+id] = "fixture desc "+name
		rows.append({"ID":id,"Name":name,"Desc":8000+id,"Message":9000+id})
	for name: String in SCHEDULE.PHASE2_REPORTS:
		id += 1
		fixture_desc[9000+id] = "fixture "+name
		rows.append({"ID":id,"Name":name,"Desc":0,"Message":9000+id})
	var reports: Dictionary = SCHEDULE.report_rows_from(rows,describe)
	# Synthetic numbers, deliberately not the original ones.
	return {"ok":true,"scroll_id":9001,"limit_level":30,"slot_capacity":4,"reports":reports,"auto_buy_max":2}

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
	report_texts()
	full_loop()
	movement_wait()
	missing_scroll()
	below_limit()
	overweight()
	user_stop_and_restore()
	save_compatibility()
	features_follow_report_rows()
	save_life()
	death_keep()
	death_cancel()
	auto_buy()
	lack_items_direct_bag_edit()
	buy_first_and_options()
	bundle_purchase()
	phase2_save_compatibility()
	option_labels()
	print("SCHEDULE_RETURN: %d checks, %d failures" % [checks,failures.size()])
	print("SCHEDULE_RETURN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func full_loop() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	# The removed automatic portal policy (#1627) left in a save: dropped on
	# load, never enabled, and the schedule is the only automatic route.
	var legacy: Dictionary = auto.state.duplicate(true)
	var order: Dictionary = m.fresh()
	order["automatic"] = EXEC.legacy_policy(m,auto.state,1)
	legacy["maintenance"] = order
	auto.restore(JSON.parse_string(JSON.stringify(legacy)))
	check(not m.automatic_enabled() and not auto.state.maintenance.has("automatic") and not m.has_method("route_available"),"legacy portal policy is gone (dropped on load; no portal route API)")
	check(m.enable_schedule(true,true).ok and m.schedule_enabled() and not m.automatic_enabled(),"schedule enabled; the only automatic route")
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

## Report texts: Message (a DescData ID) first, else Desc, else the row Name;
## `source` says which column was used.
func report_texts() -> void:
	fixture_desc = {11:"fixture message text",12:"fixture desc text",22:"fixture desc only"}
	var rows: Array = [
		{"ID":1,"Name":SCHEDULE.RETURN_FULL,"Desc":12,"Message":11},
		{"ID":2,"Name":SCHEDULE.CANCEL_LACK_COST,"Desc":22,"Message":0},
		{"ID":3,"Name":SCHEDULE.CANCEL_OVER_WEIGHT,"Desc":"22","Message":99},
		{"ID":4,"Name":SCHEDULE.CANCEL_NPC_SHOP,"Desc":98,"Message":null},
		{"ID":5,"Name":SCHEDULE.CANCEL_USER_INPUT,"Desc":"fixture literal text"},
		{"ID":6,"Name":"NotUsedHere","Desc":12}]
	var reports: Dictionary = SCHEDULE.report_rows_from(rows,describe)
	print("SCHEDULE_REPORT_FIXTURE ",JSON.stringify(reports))
	check(reports.size() == 5 and not reports.has("NotUsedHere"),"only the report types this phase uses")
	check(reports[SCHEDULE.RETURN_FULL].text == "fixture message text" and reports[SCHEDULE.RETURN_FULL].source.begins_with("Message"),"Message DescData ID preferred over Desc")
	check(reports[SCHEDULE.CANCEL_LACK_COST].text == "fixture desc only" and reports[SCHEDULE.CANCEL_LACK_COST].source.begins_with("Desc"),"Desc used when Message is 0")
	check(reports[SCHEDULE.CANCEL_OVER_WEIGHT].text == "fixture desc only" and reports[SCHEDULE.CANCEL_OVER_WEIGHT].source.begins_with("Desc"),"Desc used when the Message ID does not resolve (numeric string ID)")
	check(reports[SCHEDULE.CANCEL_NPC_SHOP].text == SCHEDULE.CANCEL_NPC_SHOP and reports[SCHEDULE.CANCEL_NPC_SHOP].source == "Name","Name only when neither Message nor Desc resolves")
	check(reports[SCHEDULE.CANCEL_USER_INPUT].text == "fixture literal text" and reports[SCHEDULE.CANCEL_USER_INPUT].source == "Desc","literal text column kept")
	var full: Dictionary = definitions()
	for name: String in SCHEDULE.REPORTS:
		check(SCHEDULE.report_text(full,name) == "fixture "+name and SCHEDULE.report_text(full,name) != name,"fixture definitions resolve %s through DescData" % name)

## A transient movement state (e.g. the travel cooldown right after arriving
## at the hunting ground) holds the return: wait and retry, never cancel or
## use the scroll; it fires once the state clears.
func movement_wait() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true);fill(host)
	steps.clear()
	host.block = "portal_cooldown"
	var before: String = JSON.stringify([host.inventory,m.schedule_settings()])
	check(not hunt(m) and not hunt(m),"blocked movement state: no action yet")
	check(host.consumable_service.calls == 0 and JSON.stringify([host.inventory,m.schedule_settings()]) == before and m.schedule_settings().phase == "idle","waiting uses nothing and saves nothing")
	check(not m.schedule_machine.paused and m.schedule_enabled() and host.player.auto_enabled and m.schedule_machine.waiting_block == "portal_cooldown","waiting keeps the schedule and AUTO on")
	check(steps == ["wait"],"one wait diagnostic per blocking state: "+str(steps))
	host.block = ""
	check(hunt(m) and m.schedule_settings().phase == "returned" and host.consumable_service.calls == 1 and host.inventory[SCROLL] == 2,"state cleared: the return fires")
	check(m.schedule_machine.waiting_block == "" and steps == ["wait","return"],"wait then return: "+str(steps))
	step(m);step(m)
	check(m.schedule_settings().phase == "idle" and host.player.auto_enabled,"run completes after waiting")
	# The owner itself refuses with a movement state (state changed between the
	# check and the use): the pre-run record is restored and the run retries.
	host.inventory["HP 물약"] = 250;fill(host)
	var run_id: int = int(m.schedule_settings().run_id)
	host.consumable_service.refuse_block = "movement_locked"
	steps.clear()
	check(not hunt(m),"owner movement refusal: no action")
	var held: Dictionary = m.schedule_settings()
	check(held.phase == "idle" and int(held.run_id) == run_id and held.record.is_empty() and host.inventory[SCROLL] == 2 and not m.schedule_machine.paused and host.player.auto_enabled,"owner movement refusal: run restored, scroll kept, no cancel")
	check(steps == ["wait"],"owner movement refusal reports the wait: "+str(steps))
	host.consumable_service.refuse_block = ""
	check(hunt(m) and m.schedule_settings().phase == "returned" and host.inventory[SCROLL] == 1,"retry after the owner state clears")
	step(m);step(m)
	# Stun, fear and hold are not travel locks: the owner's refusal cancels
	# the run (no retry), and the scroll is kept.
	host.inventory["HP 물약"] = 250;fill(host)
	host.block = "stunned";host.consumable_service.refuse_block = "stunned"
	steps.clear()
	check(hunt(m),"stunned: the return is attempted and refused")
	check(not steps.has("wait") and m.schedule_machine.waiting_block == "" and m.schedule_machine.paused and host.inventory[SCROLL] == 1,"stunned refusal cancels without retry and keeps the scroll: "+str(steps))
	host.block = "";host.consumable_service.refuse_block = ""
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
	m.schedule_started=true
	# The original limit is above 82% (ConstantData WeightPenaltyLevel2), not 100%.
	host.weight = 820
	check(not hunt(m) and host.consumable_service.calls == 0,"82%: hunting continues")
	host.weight = 821
	host.inventory["HP 물약"] = 0
	check(hunt(m) and host.consumable_service.calls == 0 and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_OVER_WEIGHT and not host.player.auto_enabled,"overweight with nothing to store or sell: CancelByOverWeight, no return")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(not m.schedule_edit_locked(),"internal cancellation cannot lock the next ordinary AUTO session")
	host.free()
	# Registered goods in the bag: stored and sold in town first.
	made = setup();host = made[0];m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.weight = 900
	host.inventory["HP 물약"] = 10
	steps.clear()
	check(hunt(m) and host.consumable_service.calls == 1 and m.schedule_settings().phase == "returned","overweight with goods to store: the return scroll first")
	step(m);host.weight = 500;step(m)
	check(steps.has("deposit") and steps.has("sell") and m.schedule_settings().phase == "idle" and host.reenter_calls.size() == 1 and host.player.auto_enabled,"light again after storing: back to the hunting ground %s" % [steps])
	# Still too heavy after the town step: it ends there, no second return.
	host.weight = 900
	host.inventory["HP 물약"] = 10
	check(hunt(m) and m.schedule_settings().phase == "returned","second return")
	step(m);step(m)
	check(m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_OVER_WEIGHT and host.reenter_calls.size() == 1 and not host.player.auto_enabled,"still overweight in town: CancelByOverWeight, no re-entry")
	host.free()
	# No return scroll: the same original cancel.
	made = setup();host = made[0];m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.weight = 900
	host.inventory["HP 물약"] = 10
	host.inventory.erase(SCROLL)
	check(hunt(m) and host.consumable_service.calls == 0 and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_OVER_WEIGHT,"overweight without a return scroll: CancelByOverWeight")
	host.free()

func user_stop_and_restore() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	host.player.set_auto_enabled(true);m.mode_changed(true);fill(host)
	check(not m.schedule_edit_locked(),"ordinary AUTO with return enabled is not a running schedule")
	check(hunt(m) and m.schedule_settings().phase == "returned","run started")
	check(m.schedule_edit_locked(),"in-flight return locks edits")
	# Reload mid-run: the record survives and waits for AUTO.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(auto.state))
	auto.restore(saved)
	check(m.schedule_settings().phase == "returned" and m.schedule_machine.paused and m.reconnect_wait,"mid-run save loads paused")
	check(not m.schedule_edit_locked(),"paused return is not running")
	step(m)
	check(m.schedule_settings().phase == "returned","paused run does not advance")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	step(m)
	check(m.schedule_settings().phase == "stocked","AUTO on resumes the saved run")
	check(m.schedule_edit_locked(),"resumed return locks edits")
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
	var settings: Dictionary=m.schedule_settings()
	settings.presets={"active":2,"lists":[[4,14],[4],range(1,11)]}
	check(m.schedule_save(settings),"three manual lists can share a ground and hold ten slots")
	var saved: Dictionary=JSON.parse_string(JSON.stringify(auto.state))
	check(AUTO.valid(saved),"character presets survive JSON conversion")
	auto.restore(saved)
	check(m.schedule_settings().presets.lists[2].size()==10,"ten manual slots restored")
	for invalid: Variant in [null,{},{"active":0,"lists":[[],[],[]]},{"active":4,"lists":[[],[],[]]},{"active":1,"lists":[[],[]]},{"active":1,"lists":[[],[],range(1,12)]},{"active":2,"lists":[[4,4.0],[],[]]},{"active":1,"lists":[[1.5],[],[]]},{"active":1,"lists":[[0],[],[]]}]:
		var broken: Dictionary=auto.state.duplicate(true)
		broken.maintenance.schedule.presets=invalid
		check(not AUTO.valid(broken),"reject invalid preset shape or identity: "+str(invalid))
	for bad: Dictionary in [{"phase":"walking"},{"run_id":-1},{"mode":"other"},{"phase":"returned","record":{}},{"record":{"kind":"source","land_id":4,"cell":[1]}}]:
		var broken: Dictionary = auto.state.duplicate(true)
		broken.maintenance.schedule.merge(bad,true)
		check(not AUTO.valid(broken),"invalid schedule rejected "+JSON.stringify(bad))
	host.free()

# --- Phase (a)-2 ----------------------------------------------------------------

## Each (a)-2 feature runs only while its own original report rows exist.
func features_follow_report_rows() -> void:
	var full: Dictionary = definitions()
	for name: String in SCHEDULE.FEATURES:
		check(SCHEDULE.feature(full,name),"feature %s available with its report rows" % name)
		var partial: Dictionary = full.duplicate(true)
		partial.reports.erase(SCHEDULE.FEATURES[name][0])
		check(not SCHEDULE.feature(partial,name),"feature %s unavailable without %s" % [name,SCHEDULE.FEATURES[name][0]])
	var no_max: Dictionary = full.duplicate(true)
	no_max["auto_buy_max"] = 0
	check(not SCHEDULE.feature(no_max,"buy"),"auto-buy unavailable without the original AutoBuyMaxCount")
	for name: String in SCHEDULE.PHASE2_REPORTS:
		check(SCHEDULE.report_text(full,name) == "fixture "+name,"phase (a)-2 report %s resolves through DescData" % name)

## ReturnBySaveLife / CancelBySaveLife.
func save_life() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	check(not m.schedule_set_options({"save_life_percent":101}).ok and int(m.schedule_settings().save_life_percent) == 0,"HP percent above 100 refused")
	check(not m.schedule_set_options({"buy_list":[]}).ok and not m.schedule_set_options({"unknown":1}).ok,"options API refuses the buy list and unknown keys")
	check(m.schedule_set_options({"save_life_percent":30}).ok and int(m.schedule_settings().save_life_percent) == 30,"자동 귀환 HP percent saved")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.hp = 31
	check(not hunt(m) and host.consumable_service.calls == 0,"HP above the set percent: hunting continues")
	host.hp = 30;fill(host)
	steps.clear()
	check(hunt(m),"HP at the set percent acts")
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_SAVE_LIFE and host.inventory[SCROLL] == 2 and host.in_town,"ReturnBySaveLife (before ReturnByFullInventory): return scroll -1, town")
	check(host.hud.messages.has("fixture "+SCHEDULE.RETURN_SAVE_LIFE) and not host.player.auto_enabled,"ReturnBySaveLife text shown, AUTO off in town")
	step(m)
	check(m.schedule_settings().phase == "stocked","town steps done")
	step(m);step(m)
	check(m.schedule_settings().phase == "stocked" and host.reenter_calls.is_empty() and steps.count("heal_wait") == 1,"re-entry waits while HP stays at or below the set percent (one wait step)")
	host.hp = 31
	step(m)
	check(m.schedule_settings().phase == "idle" and host.reenter_calls.size() == 1 and host.player.auto_enabled,"HP above the percent: re-entry and AUTO")
	check(steps == ["return","deposit","sell","heal_wait","reenter","resume"],"save-life step order: "+str(steps))
	# No return item: CancelBySaveLife; nothing used.
	host.inventory.erase(SCROLL)
	host.hp = 10
	var before: String = JSON.stringify([host.inventory,host.gold])
	check(hunt(m) and m.schedule_settings().phase == "idle" and JSON.stringify([host.inventory,host.gold]) == before,"low HP without a return scroll: nothing used")
	check(m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_SAVE_LIFE and not host.player.auto_enabled and m.schedule_settings().report == SCHEDULE.CANCEL_SAVE_LIFE,"CancelBySaveLife text and schedule stop")
	# A refused return (no-return area) with low HP is also CancelBySaveLife.
	host.inventory[SCROLL] = 1
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.consumable_service.refuse = "fixture area refusal"
	check(hunt(m) and m.schedule_settings().report == SCHEDULE.CANCEL_SAVE_LIFE and "fixture area refusal" in m.schedule_machine.status and host.inventory[SCROLL] == 1,"refused low-HP return: CancelBySaveLife with the owner's reason, scroll kept")
	host.consumable_service.refuse = ""
	# 0 = off: low HP alone never returns.
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(m.schedule_set_options({"save_life_percent":0}).ok,"자동 귀환 off")
	host.inventory.erase("loot a");host.inventory.erase("loot b")
	var calls: int = host.consumable_service.calls
	check(not hunt(m) and m.schedule_settings().phase == "idle" and host.consumable_service.calls == calls,"save life off: low HP does not return")
	# Missing original rows: the option has no effect.
	check(m.schedule_set_options({"save_life_percent":50}).ok,"on again")
	var partial: Dictionary = definitions()
	partial.reports.erase(SCHEDULE.RETURN_SAVE_LIFE)
	m.schedule_definitions_override = partial
	check(not hunt(m) and host.consumable_service.calls == calls,"without the original ReturnBySaveLife row nothing returns on HP")
	host.free()

func die(host, m, item: bool = true) -> void:
	# Mirrors world._respawn_player: position and AUTO before the existing
	# death runtime saves the death and turns AUTO off.
	var hunting: bool = host.player.auto_enabled
	var record: Dictionary = host.auto_schedule_position()
	host.death_recovery.die(item)
	host.player.set_auto_enabled(false);m.mode_changed(false)
	m.schedule_after_death(hunting,record)

## ReturnByDead with 사망 시 스케줄 유지 and 자동 복구 (AutoRestoreExp/Item).
func death_keep() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok and m.schedule_set_options({"keep_on_death":true,"restore":true}).ok,"enabled with keep-on-death and auto restore")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.player.global_position = Vector2(60,0)
	steps.clear()
	var gold: int = host.gold
	die(host,m)
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.phase == "dead" and schedule.report == SCHEDULE.RETURN_DEAD and schedule.record.position == [60.0,0.0] and int(schedule.run_id) == 1,"ReturnByDead: death position recorded, run kept")
	check(host.hud.messages.has("fixture "+SCHEDULE.RETURN_DEAD) and host.consumable_service.calls == 0,"ReturnByDead text; no return scroll used")
	step(m)
	check(host.death_recovery.resurrect_calls == 1 and host.hp > 0 and host.in_town and m.schedule_settings().phase == "returned","existing resurrection in the restart village")
	step(m)
	check(host.death_recovery.free == 1 and host.death_recovery.active_losses("exp").is_empty() and host.death_recovery.active_losses("item").is_empty(),"AutoRestoreExp used one free restore; AutoRestoreItem restored the item")
	check(host.gold == gold-500+200 and m.schedule_settings().phase == "stocked","item restore paid adena, then deposit/sale")
	step(m)
	check(m.schedule_settings().phase == "idle" and host.player.global_position == Vector2(60,0) and host.player.auto_enabled,"re-entry at the death position and AUTO")
	check(steps == ["dead","resurrect","restore_exp","restore_item","deposit","sell","reenter","resume"],"death step order: "+str(steps))
	# A second death: one free restore left → kept again; the third is cancelled.
	host.inventory["HP 물약"] = 250
	die(host,m,false)
	check(m.schedule_settings().phase == "dead","second death kept (one free restore left)")
	step(m);step(m);step(m)
	check(m.schedule_settings().phase == "idle" and host.death_recovery.free == 0 and host.player.auto_enabled,"second run used the last free restore")
	die(host,m,false)
	check(m.schedule_settings().phase == "idle" and m.schedule_settings().report == SCHEDULE.CANCEL_DEAD and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_DEAD,"no free restore left: CancelByDead")
	host.free()

func death_cancel() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled (keep-on-death off)")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	die(host,m)
	check(m.schedule_settings().phase == "idle" and m.schedule_settings().report == SCHEDULE.CANCEL_DEAD and m.schedule_machine.status == "fixture "+SCHEDULE.CANCEL_DEAD and host.death_recovery.resurrect_calls == 0,"keep-on-death off: CancelByDead, no automatic resurrection")
	check(m.schedule_machine.status != "fixture "+SCHEDULE.CANCEL_USER_INPUT,"a death is not CancelByUserInput")
	# Not hunting (AUTO off) when dying: the schedule is not involved.
	host.death_recovery.resurrect();m.schedule_machine.paused = false;m.schedule_machine.status = ""
	check(m.schedule_set_options({"keep_on_death":true}).ok,"keep on")
	die(host,m)
	check(m.schedule_settings().phase == "idle" and m.schedule_machine.status == "" and host.death_recovery.resurrect_calls == 1,"death outside schedule hunting: no schedule action")
	# A death during the town steps cancels the run.
	host.death_recovery.resurrect()
	host.player.set_auto_enabled(true);m.mode_changed(true);fill(host)
	check(hunt(m) and m.schedule_settings().phase == "returned","run started")
	die(host,m)
	check(m.schedule_settings().phase == "idle" and m.schedule_settings().report == SCHEDULE.CANCEL_DEAD and m.schedule_settings().record.is_empty(),"death during the town steps: CancelByDead")
	host.free()

## 자동 구매 - 잡화상 (BuyMerchant) and ReturnByLackItems.
func auto_buy() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok,"enabled")
	var registered: Dictionary = m.schedule_register_buy(40,5)
	check(registered.ok and int(registered.entry.offer_id) == 501 and registered.entry.key == "fixture potion","registration picks the lowest general-store offer the existing quote accepts")
	check(not m.schedule_register_buy(42,3).ok,"an item only bought (BuyList action) cannot be registered")
	check(not m.schedule_register_buy(40,0).ok,"count 0 refused")
	check(m.schedule_register_buy(41,3).ok,"second registration")
	check(not m.schedule_register_buy(43,1).ok and m.schedule_settings().buy_list.size() == 2,"AutoBuyMaxCount (fixture 2) limits the registrations")
	check(m.schedule_register_buy(40,6).ok and m.schedule_settings().buy_list.size() == 2 and int(m.schedule_settings().buy_list[0].count) == 6,"an existing registration can be updated at the limit")
	check(m.schedule_unregister_buy(41).ok and m.schedule_register_buy(41,3).ok,"unregister and register again")
	check(m.schedule_set_options({"buy":true}).ok,"자동 구매 on")
	# The bought stacks take bag slots: a larger synthetic bag keeps the
	# ReturnByFullInventory trigger out of this loop.
	m.schedule_definitions_override["slot_capacity"] = 10
	host.player.set_auto_enabled(true);m.mode_changed(true)
	host.inventory["fixture potion"] = 2;host.inventory["fixture arrow"] = 3
	check(not hunt(m) and host.consumable_service.calls == 0,"registered items above 0: hunting continues")
	host.inventory.erase("fixture potion")
	steps.clear()
	var gold: int = host.gold
	check(hunt(m),"a registered item at 0 acts")
	check(m.schedule_settings().phase == "returned" and m.schedule_settings().report == SCHEDULE.RETURN_LACK_ITEMS and host.inventory[SCROLL] == 2 and host.hud.messages.has("fixture "+SCHEDULE.RETURN_LACK_ITEMS),"ReturnByLackItems: return scroll -1, report text")
	step(m)
	check(m.schedule_settings().phase == "stocked" and host.source_shop.bought.is_empty(),"buy runs after deposit/sale")
	step(m)
	check(host.inventory["fixture potion"] == 6 and host.inventory["fixture arrow"] == 3 and host.source_shop.bought == [[501,6]],"only the shortfall is bought through the existing merchant purchase")
	check(host.gold == gold+200-60 and host.hud.messages.has("fixture "+SCHEDULE.BUY_MERCHANT),"adena paid; BuyMerchant text shown")
	check(m.schedule_settings().phase == "idle" and host.player.auto_enabled and steps == ["return","deposit","sell","buy","reenter","resume"],"buy then re-entry: "+str(steps))
	# Not enough adena: CancelByLackCost, nothing bought.
	host.inventory.erase("fixture potion")
	host.inventory["HP 물약"] = 2
	check(hunt(m) and m.schedule_settings().phase == "returned","return for the lacking item")
	step(m)
	host.gold = 5
	step(m)
	check(m.schedule_settings().phase == "idle" and m.schedule_settings().report == SCHEDULE.CANCEL_LACK_COST and not host.inventory.has("fixture potion") and host.reenter_calls.size() == 1,"adena short: CancelByLackCost, no purchase, no re-entry")
	# Auto-buy off: an item at 0 does not return.
	host.gold = 10000
	check(m.schedule_set_options({"buy":false}).ok,"자동 구매 off")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	var calls: int = host.consumable_service.calls
	check(not hunt(m) and host.consumable_service.calls == calls,"auto-buy off: no ReturnByLackItems")
	host.free()

## Regression of the #1638 original-pack auto-buy loop: the registered stack
## was set to 0 by a direct bag edit while its receipted physical record
## stayed. Saves that stage no bag (the schedule settings) still pass, but the
## return scroll's save stages the bag and the ownership proof refuses it, so
## the scroll owner reports "이동 저장 실패 · 이전 위치와 소지 상태를 복원합니다".
## The run cancels cleanly (scroll kept, schedule idle, AUTO off, the reason
## shown). The same count reached through the owner (record and count leave
## together) completes ReturnByLackItems → BuyMerchant → re-entry.
func lack_items_direct_bag_edit() -> void:
	var made: Array = setup();var host = made[0];var m = made[2]
	check(m.enable_schedule(true,true).ok and m.schedule_register_buy(40,2).ok and m.schedule_set_options({"buy":true}).ok,"enabled with one registration")
	m.schedule_definitions_override["slot_capacity"] = 10
	host.inventory["fixture potion"] = 2
	host.physical["fixture potion"] = 2
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(not hunt(m),"registered item held: hunting continues")
	# The direct edit the pack test made: the count goes, the record stays.
	host.inventory.erase("fixture potion")
	var scrolls: int = int(host.inventory[SCROLL])
	var start: Vector2 = host.player.global_position
	steps.clear()
	check(hunt(m),"count 0 acts")
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.phase == "idle" and schedule.record.is_empty() and schedule.report == "" and int(host.inventory[SCROLL]) == scrolls and host.player.global_position == start and not host.in_town and not host.player.auto_enabled,"bag/record mismatch: the scroll save is refused, nothing used or moved, the run cancels")
	check(m.schedule_machine.paused and m.schedule_machine.status == SAVE_REFUSED and host.hud.messages.has(SAVE_REFUSED) and steps == ["cancel"],"the scroll owner's save failure is the cancel reason: "+str(steps))
	check(host.source_shop.bought.is_empty() and host.reenter_calls.is_empty(),"nothing bought, no re-entry")
	# Through the owner: the physical record leaves with the count.
	host.physical.erase("fixture potion")
	host.player.set_auto_enabled(true);m.mode_changed(true)
	steps.clear()
	check(hunt(m) and m.schedule_settings().phase == "returned" and m.schedule_settings().report == SCHEDULE.RETURN_LACK_ITEMS and int(host.inventory[SCROLL]) == scrolls-1,"owner-consistent count 0: ReturnByLackItems with the scroll")
	step(m);step(m)
	check(int(host.inventory.get("fixture potion",0)) == 2 and host.source_shop.bought == [[501,2]] and m.schedule_settings().phase == "idle" and host.player.auto_enabled and steps == ["return","deposit","sell","buy","reenter","resume"],"buy then re-entry: "+str(steps))
	host.free()

## 스케줄 시작 전 부족한 소모품 구매 먼저 시작, and option changes during a run.
func bundle_purchase() -> void:
	var made: Array=setup()
	var host=made[0]
	var m=made[2]
	host.gold=50000
	var shop=host.source_shop
	shop.bundle=3
	var candidates: Array=m.schedule_buy_candidates()
	check(candidates.size()==3 and shop.catalog.scans==1,"one grouped read of all MerchantGoods")
	var selection: Dictionary=candidates[1]
	check(m.enable_schedule(true,true).ok and m.schedule_register_buy(41,3002,selection).ok and shop.catalog.scans==1,"register selected offer without another table read")
	check(m.schedule_set_options({"buy":true,"buy_first":true}).ok,"enable start trigger")
	host.inventory["fixture arrow"]=1
	var reads: int=shop.catalog.scans
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(shop.bought==[[510,1001]] and host.gold==39990 and host.inventory["fixture arrow"]==3004,"3001 missing -> 1001 three-item lots")
	host.player.set_auto_enabled(false);m.mode_changed(false)
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(shop.catalog.scans==reads and shop.bought.size()==1 and host.gold==39990,"no repeated charge or catalog scan")
	host.inventory["fixture arrow"]=1
	shop.catalog.goods[3].MerchantsID=88
	check(not m.schedule_buy(m.schedule_settings().buy_list[0],3001).ok and host.gold==39990,"changed merchant refused")
	host.free()

func buy_first_and_options() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	check(m.enable_schedule(true,true).ok and m.schedule_register_buy(41,3).ok,"enabled with one registration")
	check(m.schedule_set_options({"buy":true,"buy_first":true}).ok,"buy first on")
	host.inventory["fixture arrow"] = 1
	steps.clear()
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(host.inventory["fixture arrow"] == 3 and host.source_shop.bought == [[510,2]] and steps == ["buy_first"] and m.schedule_settings().phase == "idle","schedule start buys the shortfall first, in place")
	host.player.set_auto_enabled(false);m.mode_changed(false)
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(host.source_shop.bought.size() == 1 and steps == ["buy_first","buy_first"],"nothing short: nothing bought")
	check(m.schedule_set_options({"buy_first":false}).ok,"buy first off")
	host.inventory["fixture arrow"] = 1
	host.player.set_auto_enabled(false);m.mode_changed(false)
	host.player.set_auto_enabled(true);m.mode_changed(true)
	check(host.inventory["fixture arrow"] == 1 and host.source_shop.bought.size() == 1,"buy first off: start buys nothing")
	fill(host)
	check(hunt(m) and m.schedule_settings().phase == "returned","run started")
	check(not m.schedule_set_options({"restore":true}).ok and not m.schedule_register_buy(40,1).ok and not m.schedule_unregister_buy(41).ok,"options and registrations are locked during a run")
	host.free()

func phase2_save_compatibility() -> void:
	var made: Array = setup();var host = made[0];var auto = made[1];var m = made[2]
	# A phase (a)-1 save (no (a)-2 keys) loads with the defaults.
	var old: Dictionary = auto.state.duplicate(true)
	old["maintenance"] = m.fresh()
	old.maintenance["schedule"] = {"mode":SCHEDULE.MODE,"enabled":true,"deposit":true,"sell":true,"phase":"idle","run_id":2,"completed_run_id":2,"report":"","record":{}}
	check(AUTO.valid(old),"phase (a)-1 schedule save loads")
	auto.restore(JSON.parse_string(JSON.stringify(old)))
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.enabled and int(schedule.save_life_percent) == 0 and not schedule.keep_on_death and not schedule.restore and not schedule.buy and not schedule.buy_first and schedule.buy_list.is_empty(),"(a)-2 options default off")
	check(m.schedule_set_options({"keep_on_death":true,"save_life_percent":40}).ok and m.schedule_register_buy(40,2).ok,"(a)-2 options saved")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(auto.state))
	check(AUTO.valid(saved),"(a)-2 schedule round-trips")
	auto.restore(saved)
	check(int(m.schedule_settings().save_life_percent) == 40 and m.schedule_settings().keep_on_death and m.schedule_settings().buy_list.size() == 1,"(a)-2 options survive reload")
	for bad: Dictionary in [{"save_life_percent":101},{"save_life_percent":-1},{"keep_on_death":"yes"},{"buy_first":1},{"buy_list":{}},
		{"buy_list":[{"item_class_id":40,"offer_id":501,"key":"a","count":0}]},{"buy_list":[{"item_class_id":40,"offer_id":501,"key":"","count":1}]},
		{"buy_list":[{"item_class_id":40,"offer_id":501,"key":"a","count":1},{"item_class_id":40,"offer_id":502,"key":"b","count":1}]},
		{"phase":"dead","record":{}}]:
		var broken: Dictionary = auto.state.duplicate(true)
		broken.maintenance.schedule.merge(bad,true)
		check(not AUTO.valid(broken),"invalid (a)-2 schedule rejected "+JSON.stringify(bad))
	# A run saved in the "dead" phase loads paused and continues on AUTO.
	var dead: Dictionary = auto.state.duplicate(true)
	dead.maintenance.schedule.merge({"phase":"dead","run_id":3,"completed_run_id":2,"report":SCHEDULE.RETURN_DEAD,"record":{"kind":"map","map_id":"test_map","position":[1,2]}},true)
	check(AUTO.valid(JSON.parse_string(JSON.stringify(dead))),"dead-phase save valid")
	auto.restore(JSON.parse_string(JSON.stringify(dead)))
	check(m.schedule_machine.paused and m.reconnect_wait,"dead-phase save loads paused")
	host.free()

## Option labels resolve by the original widget path (TextDesc, any case);
## a missing row gives "" so the screen shows its fallback or nothing.
## Fixture rows (synthetic texts, not the original ones).
func option_labels() -> void:
	var rows: Array = [{"TextDesc":str(SCHEDULE.OPTION_LABELS.keep_on_death).to_lower(),"Text":" fixture keep "},
		{"TextDesc":SCHEDULE.OPTION_LABELS.help,"Text":"fixture help"},
		{"TextDesc":"OTHER_WINDOW\\LABEL_1","Text":"not a schedule row"},
		{"TextDesc":SCHEDULE.OPTION_LABELS.restore,"Text":""}]
	var texts: Dictionary = SCHEDULE.option_texts_from(rows)
	check(texts.size() == 2 and SCHEDULE.option_label("keep_on_death",texts) == "fixture keep" and SCHEDULE.option_label("help",texts) == "fixture help","schedule option rows resolve by TextDesc: "+JSON.stringify(texts))
	check(SCHEDULE.option_label("restore",texts) == "" and SCHEDULE.option_label("buy",texts) == "" and SCHEDULE.option_label("unknown",texts) == "","missing or empty rows give no text")
	# Without the original definitions no option text is read; with them,
	# every schedule option label resolves from UIStaticTextData_Korean.
	if SCHEDULE.SOURCE.not_installed():
		check(SCHEDULE.option_texts().is_empty(),"no pack: no original option text")
	else:
		var original: Dictionary = SCHEDULE.option_texts()
		var missing: Array = []
		for key: String in SCHEDULE.OPTION_LABELS:
			if SCHEDULE.option_label(key,original).is_empty(): missing.append(key)
		check(not original.is_empty() and missing.is_empty(),"original pack: every schedule option label resolves (missing %s)" % str(missing))
