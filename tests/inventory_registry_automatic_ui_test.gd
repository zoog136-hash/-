extends SceneTree
## The registered automatic deposit / sale targets on actual Main with the pack:
## registration coverage, the normal, blessed and cursed #137 stacks as three
## different items, touch registration, and the original schedule return loop.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var folder: String = "/tmp/registry-automatic523-evidence"
var evidence: Dictionary = {}
var finished: bool = false
const DEADLINE_SECONDS: float = 900.0
func _initialize() -> void:
	if PRESENCE.absent(self,"REGISTRY_AUTO_UI_RESULT","original registry rows on actual Main"): return
	call_deferred("run")
	# Hard deadline: a stuck await must end as a reported failure, not a hang.
	create_timer(DEADLINE_SECONDS).timeout.connect(func() -> void:
		if finished: return
		failures.append("deadline %.0fs reached before the run finished" % DEADLINE_SECONDS)
		finish(1))
func finish(code: int) -> void:
	if finished: return
	finished = true
	print("REGISTRY_AUTO_UI_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(code)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("REGISTRY_AUTO_UI_FAIL: "+label)
func frames(count: int = 5) -> void:
	for _i: int in range(count): await process_frame
func freeze() -> void:
	world.set_process(false);world.field_population.set_process(false);world.player.set_physics_process(false)
	for monster: Node in world.monsters_root.get_children(): monster.set_physics_process(false)
func click(control: Control, touch: bool = true) -> void:
	await frames()
	var parent: Node = control.get_parent()
	while parent != null:
		if parent is ScrollContainer: parent.ensure_control_visible(control)
		parent = parent.get_parent()
	await frames()
	var position: Vector2 = control.get_global_transform_with_canvas()*(control.size*.5)
	for down: bool in [true,false]:
		var event: InputEvent
		if touch: event = InputEventScreenTouch.new();event.index = 15
		else: event = InputEventMouseButton.new();event.button_index = MOUSE_BUTTON_LEFT
		event.position = position;event.pressed = down;root.push_input(event,true)
	await frames()
func dialog() -> Control:
	for child: Node in hud.get_node("Root").get_children():
		if child.name == "TwilightConfirmation" and not child.is_queued_for_deletion(): return child
	return null
func capture(label: String) -> void:
	# The headless renderer never fires frame_post_draw; a capture there would
	# wait forever. Record it as not run instead of hanging.
	if DisplayServer.get_name() == "headless":
		evidence["captures_skipped"] = evidence.get("captures_skipped",[]) + [label]
		return
	await frames(8);await RenderingServer.frame_post_draw
	check(preload("res://scripts/ui/screen_capture.gd").save_screen(root, folder+"/"+label+".png") == OK,"capture "+label)
func select_source(screen: Control, id: int, bless: int = 1) -> bool:
	for index: int in range(screen.source_rows.size()):
		if int(screen.source_rows[index].ItemClassID) == id and int(screen.source_rows[index].get("ItemBlessCodeID",1)) == bless:
			screen.list.select(index);screen._select(index);return true
	return false
func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(1280,720);DisplayServer.window_set_size(root.size)
	world = load("res://Main.tscn").instantiate();root.add_child(world);await frames(12)
	check(QA.enter_game(world),"actual Main startup and class selection")
	freeze();hud = world.hud
	var auto = world.inventory_automation
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var instances_before: Dictionary = world.item_instances.duplicate(true)
	var rng_before: int = world.rng.state
	var loot_before: Dictionary = world.loot_catalog.duplicate(true)
	var registration: Dictionary = auto.refresh_catalog()
	evidence["registration"] = {"deposit":registration.get("deposit"),"sell":registration.get("sell"),"deposit_allowed":registration.get("deposit_allowed"),"sell_allowed":registration.get("sell_allowed"),"registered_keys":registration.get("registered_keys"),"missing":registration.get("missing",[])}
	print("REGISTRY_AUTO_UI_REGISTRATION ",JSON.stringify(evidence.registration))
	# 80/19/79 were the 2026-11-04 coverage with the retired drop-ZIP store
	# (docs/auto_inventory523/registry_automatic_validation.json): missing
	# then were 235/237/313/385 (deposit), 235/385 + the 4 virtual selectors
	# (sell), and the TestItem 8271 was matched through a store-installed row
	# but never allowed. The store is gone (#1531): registered_status resolves
	# 235/237/313/385 through the original definitions, and 8271 (TestItem) and
	# the virtual [자동판매] selectors 45011/45021/45031/45041 (bless 1 =
	# ItemBlessCode normal) have no original item definition, so they stay
	# unregistered and can never be selected (protection = not matched).
	var rules = auto.source_rules
	var expected_missing: Array = [["deposit",8271],["sell",45011],["sell",45021],["sell",45031],["sell",45041]]
	var missing_keys: Array = []
	for row: Dictionary in registration.get("missing",[]):
		missing_keys.append([str(row.mode),int(row.id)])
		# Pack-only evidence of why a row stays unregistered.
		var looked: Dictionary = world.source_item_definition(int(row.id))
		var native_row: Dictionary = looked.get("native_record",{})
		var rule: Dictionary = rules.definition(str(int(row.id)))
		print("REGISTRY_AUTO_UI_MISSING_ROW ",JSON.stringify({"mode":row.mode,"id":row.id,"bless":row.bless,"rule_test_item":rule.get("test_item"),"rule_virtual":rule.get("virtual"),"definition":not looked.is_empty(),"definition_test_item":looked.get("original_item",{}).get("TestItem"),"native_record":not native_row.is_empty(),"native_name":str(native_row.get("name","")),"native_display":str(native_row.get("source_display_name","")),"rule_label":str(rule.get("label","")),"native_grade":str(native_row.get("grade","")),"rule_grade":str(rule.get("grade","")),"native_bless":native_row.get("source_bless_raw"),"resolved":not rules.resolve(native_row).is_empty()}))
	missing_keys.sort();expected_missing.sort()
	var protected_ok: bool = bool(rules.definition("8271").get("test_item",false))
	for id: String in ["45011","45021","45031","45041"]: protected_ok = protected_ok and bool(rules.definition(id).get("virtual",false))
	check(registration.deposit == 83 and registration.sell == 21 and registration.deposit_allowed == 83 and registration.sell_allowed == 21 and missing_keys == expected_missing and protected_ok,"actual Main registered target coverage and TestItem protection")
	check(world.inventory == inventory_before and world.item_instances == instances_before and world.rng.state == rng_before and world.loot_catalog == loot_before,"catalog application grants no ownership and leaves RNG and legacy loot pool unchanged")
	var normal: String = "무기 마법 주문서 · 원본#137"
	var blessed: String = normal+" · 축복"
	var cursed: String = normal+" · 저주"
	var sale_name: String = "다크엘프 병사의 배지 · 원본#118692"
	# Since 1f55f6d49 (#1957) the blessed #137 stack is a catalog row
	# (BLESSED_STACK_CRAFT_ITEMS: original crafts name it). The cursed one still
	# has none: its record is the original variant of the registered base row
	# (patch523_monster_drops bless_stack_record).
	for name_: String in [normal,blessed,sale_name]: check(not world._find_catalog_item_record(name_).is_empty(),"actual registered key "+name_)
	var blessed_row: Dictionary = world._catalog_item_from_source_id("m523:item:137:bless:2")
	check(str(blessed_row.get("name","")) == blessed and world._find_catalog_item_record(blessed) == blessed_row and int(blessed_row.get("source_item_class_id",0)) == 137 and int(blessed_row.get("source_bless_raw",0)) == 2,"the blessed stack is its own catalog row")
	check(str(auto.item_record(blessed).get("name","")) == blessed and str(auto.item_record(blessed).get("sourceId","")) == "m523:item:137:bless:2" and int(auto.item_record(blessed).get("source_bless_raw",0)) == 2,"blessed keeps the exact native blessing identity")
	check(world._find_catalog_item_record(cursed).is_empty() and world._catalog_item_from_source_id("m523:item:137:bless:3").is_empty() and auto.item_record(cursed).get("name","") == cursed,"cursed is no catalog row and resolves as the base row's original variant")
	check(str(auto.item_record(cursed).get("sourceId","")) == "m523:item:137:bless:3" and int(auto.item_record(cursed).get("source_bless_raw",0)) == 3,"cursed keeps the exact native blessing identity without a catalog row")
	check(str(world._find_catalog_item_record(normal).get("sourceId","")) == "m523:item:137" and int(world._find_catalog_item_record(normal).get("source_bless_raw",1)) == 1,"the normal row stays the normal scroll")
	# Explicit isolated ownership fixtures only; production registration grants nothing.
	world.inventory[normal] = 3;world.inventory[blessed] = 5;world.inventory[cursed] = 7;world.inventory[sale_name] = 4
	world._update_hud()
	var saved_inventory: Dictionary = world.inventory.duplicate(true)
	var saved_instances: Dictionary = world.item_instances.duplicate(true)
	# The registered blessed scroll has a use: a tap opens its enchant window.
	world._on_inventory_item_activated(blessed);await frames(12)
	check(hud.active_section == "enhance" and str(hud.enhancement_scroll_name) == blessed,"a tap on the blessed scroll opens its enchant window: %s / %s" % [hud.active_section,hud.enhancement_scroll_name])
	check(world.inventory == saved_inventory and world.item_instances == saved_instances and world._quickslot_item_supported(blessed),"opening it spends nothing, and it may go on a quick slot")
	var enchant: Variant = hud.original_main_ui_controller.enchant_window() if is_instance_valid(hud.original_main_ui_controller) else null
	if enchant != null and enchant.is_open(): enchant._close_requested()
	hud._close_workspace();await frames(6)
	check(hud.active_section != "enhance" and not (enchant != null and enchant.is_open()),"the enchant window is closed again")
	# The cursed balance has no linked use: it is refused, never enchanted by name.
	hud.message_label.text = ""
	world._on_inventory_item_activated(cursed);await frames(6)
	check(message_text() == world.UNLINKED_BLESS_STACK_REASON and hud.active_section != "enhance","a cursed name balance is refused with its reason: "+message_text())
	check(world.inventory == saved_inventory and world.item_instances == saved_instances and not world._quickslot_item_supported(cursed),"unlinked use effects cannot fall through into name-based enhancement/quickslot consumption")
	check(auto.set_source_only(true).ok,"native-only selection enabled")
	hud.open_inventory_automation_settings("deposit");await frames()
	var screen: Control = hud.transaction_view
	check(select_source(screen,137,2) and screen.held_options.size() == 1 and screen._chosen_held().name == blessed,"actual source row selects exact registered blessed stack")
	screen.keep.value = 2;await click(screen.register)
	check(auto.contains("deposit",blessed,"") and not auto.contains("deposit",normal,"") and not auto.contains("deposit",cursed,""),"touch selects only explicit blessing identity")
	check(auto.preview("deposit").cart.size() == 1 and auto.preview("deposit").cart[0].quantity == 3,"source JSON numeric blessing membership actually deposits intended quantity")
	await capture("registered-blessing-1280x720")
	hud.open_inventory_automation_settings("sell");await frames();screen = hud.transaction_view
	check(select_source(screen,118692) and not screen.register.disabled,"actual newly registered merchant target appears")
	screen.keep.value = 1;await click(screen.register)
	check(auto.preview("sell").payment == 3000,"confirmed original1000-unit NPC price used by actual registered source ID")
	var m = auto.maintenance
	var chosen: Dictionary = {}
	var closest: float = INF
	for portal: Dictionary in m.portals():
		var position := Vector2(portal.position[0],portal.position[1])
		var path: PackedVector2Array = world.find_world_path(world.player.global_position,position)
		var distance: float = world.player.global_position.distance_to(position)
		if distance > float(portal.radius) and not path.is_empty() and m.safe_walk(path,str(portal.id)) and distance < closest: closest = distance;chosen = portal
	# Pack-only evidence of the current map's portals (the manual one-shot
	# portal maintenance still uses the existing contract).
	var field = world.get("field_map")
	var raw_portals: Array = field.data.get("portal",[]) if field != null else []
	var rejected: Array = []
	for portal: Dictionary in raw_portals:
		var contract: Dictionary = m._portal_contract(portal)
		rejected.append({"id":str(portal.get("id","")),"target_map":str(portal.get("target_map","")),"contract_ok":contract.get("ok",false),"reason":str(contract.get("reason",""))})
	print("REGISTRY_AUTO_UI_PORTALS ",JSON.stringify({"active_map_id":str(world.active_map_id),"source_map84":bool(field.get_meta("source_map84",false)) if field != null else false,"player":[world.player.global_position.x,world.player.global_position.y],"level":world.level,"portal_count":raw_portals.size(),"portals":rejected}))
	# Phase (a)-2 (coordinator-approved 2026-12-10): the TWILIGHT automatic
	# portal policy and its #1627 no-route fallback are removed; the original
	# 스케줄 return route is the only automatic maintenance on every map.
	evidence["branch"] = "schedule_only"
	print("REGISTRY_AUTO_UI_BRANCH ",JSON.stringify({"branch":evidence.branch,"active_map_id":str(world.active_map_id),"contract_portals":m.portals().size(),"walking_candidate":not chosen.is_empty()}))
	await no_route_branch(screen,normal,blessed,cursed,sale_name)
	print("REGISTRY_AUTOMATIC_UI: %d checks, %d failures" % [checks,failures.size()])
	world.queue_free();await frames();finish(0 if failures.is_empty() else 1)
func message_text() -> String:
	return str(hud.message_label.text) if hud.get("message_label") != null else ""
func state_key() -> String:
	return JSON.stringify([world.inventory,world.gold,world.inventory_automation.state,world.warehouse.snapshot()])
func no_route_branch(screen: Control, normal: String, blessed: String, cursed: String, sale_name: String) -> void:
	var auto = world.inventory_automation
	var m = auto.maintenance
	check(not (load("res://scripts/warehouse/inventory_maintenance.gd") as Script).get_script_constant_map().has("NO_ROUTE_MESSAGE") and not m.has_method("route_available") and not m.has_method("disable_automatic"),"the automatic portal route and its no-route fallback no longer exist")
	screen._refresh_maintenance();await frames()
	check(screen.find_child("MaintenanceAutomaticEnable",true,false) == null and screen.find_child("MaintenanceAutomaticDisable",true,false) == null and screen.find_child("MaintenanceResumeAuto",true,false) == null,"settings screen has no automatic portal controls")
	check(screen.find_child("ScheduleReturnEnable",true,false) != null and screen.find_child("MaintenanceStart",true,false) != null,"settings screen keeps the schedule route and the manual portal run")
	var before: String = state_key()
	# A policy saved by the removed code (on a map that had a portal) loads
	# without crash; its automatic field is dropped and it never runs.
	var today: int = preload("res://scripts/quests/quest_service.gd").korean_daily_key(m._now())
	var next: Dictionary = auto.state.duplicate(true)
	var policy: Dictionary = m.fresh()
	policy.merge({"map_id":"saved_portal_map","portal_id":"saved_portal","revision":1,"rules_sha":auto.source_rules.fingerprint(),"automatic":{"mode":"twilight_existing_auto_day_once_v1","enabled":true,"resume_auto":true,"scope":m._scope(auto.state),"configured_day":today,"last_started_day":-1,"last_completed_day":-1,"run_day":-1}},true)
	next["maintenance"] = policy
	check(auto.valid(next) and world._save_game(true,{auto.KEY:next}) == OK,"saved automatic policy fixture written through the existing save")
	world._load_game(true);freeze()
	check(not auto.state.maintenance.has("automatic") and not m.automatic_enabled() and not m.reconnect_wait and not m.settings().armed and str(m.settings().portal_id) == "saved_portal","saved automatic policy loads without crash; its automatic field is dropped")
	before = state_key()
	hud.open_macro_info();await frames()
	check(hud.workspace.find_child("AutoMaintenanceSettings",true,false) != null,"existing AUTO settings links the maintenance settings")
	await click(hud.workspace.find_child("AutoSettingToggle",true,false),false)
	hud._close_workspace();await frames()
	check(world.player.auto_enabled,"existing AUTO hunting toggle still works")
	m.next_automatic_check_ms = 0
	world._run_auto_hunt()
	check(not m.settings().armed and not m.automatic_enabled() and not m.paused and world.player.auto_enabled,"hunting consumer starts no portal maintenance and keeps AUTO")
	check(state_key() == before,"hunting frames leave inventory, gold, warehouse and settings unchanged")
	m.next_automatic_check_ms = 0;world._run_auto_hunt()
	check(not m.settings().armed and state_key() == before,"repeated hunting frames stay idle")
	world.player.set_auto_enabled(false)
	# Manual transactions and registration remain available.
	var gold_before: int = world.gold
	var deposit: Dictionary = auto.execute("deposit",auto._stamp("deposit"))
	check(deposit.get("ok",false) and world.inventory[blessed] == 2 and world.warehouse.stacks[blessed] == 3 and world.inventory[normal] == 3 and world.inventory[cursed] == 7,"manual registered deposit still works without a route")
	var sale: Dictionary = auto.execute("sell",auto._stamp("sell"))
	check(sale.get("ok",false) and world.inventory[sale_name] == 1 and world.gold == gold_before+3000,"manual registered sale still works without a route")
	hud.open_inventory_automation_settings("deposit");await frames();screen = hud.transaction_view
	check(select_source(screen,137,1) and not screen.register.disabled,"manual registration control stays enabled without a route")
	screen.keep.value = 1;await click(screen.register)
	check(auto.contains("deposit",normal,""),"manual registration still saves without a route")
	world._load_game(true);freeze()
	check(auto.contains("deposit",normal,"") and world.warehouse.stacks[blessed] == 3 and world.gold == gold_before+3000 and not m.settings().armed,"manual results survive reload")
	await schedule_loop(normal,blessed,sale_name)

## Original 523 스케줄 return route (phase (a)-1), one full loop on the original
## map: ReturnByFullInventory → return scroll → town → 자동 보관 → 자동 판매 →
## re-entry → AUTO. Bag filler stacks, the level and the scroll count are
## explicit test ownership fixtures; every rule value is read from the pack.
func schedule_loop(normal: String, blessed: String, sale_name: String) -> void:
	var auto = world.inventory_automation
	var m = auto.maintenance
	var SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
	var definitions: Dictionary = SCHEDULE.read_definitions()
	print("SCHEDULE_LOOP_DEFINITIONS ",JSON.stringify(definitions))
	check(definitions.get("ok",false),"original schedule constants and report types read from the pack")
	if not definitions.get("ok",false): return
	# Report texts come from the original Message/Desc DescData IDs, never the
	# internal row Name.
	for name: String in SCHEDULE.REPORTS:
		var report: Dictionary = definitions.reports.get(name,{})
		var text: String = str(report.get("text",""))
		print("SCHEDULE_LOOP_REPORT ",JSON.stringify({"name":name,"text":text,"source":report.get("source","")}))
		check(not text.strip_edges().is_empty() and text != name and str(report.get("source","Name")) != "Name","report %s text resolved from the original DescData (not the row Name)" % name)
	var scroll_id: int = int(definitions.scroll_id)
	var limit: int = int(definitions.limit_level)
	m.schedule_step_listener = func(name: String, detail: Dictionary) -> void:
		var spot: Dictionary = world.auto_schedule_position()
		print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":name,"detail":detail,"position":spot,"auto":world.player.auto_enabled,"gold":world.gold}))
		if name == "cancel" and str(detail.get("text","")).contains("저장"): save_failure(detail)
	hud.open_inventory_automation_settings("sell");await frames()
	var screen: Control = hud.transaction_view
	var enable: Button = screen.find_child("ScheduleReturnEnable",true,false)
	check(enable != null,"settings screen has the schedule return control")
	var level_before: int = world.level
	world.level = mini(world.level,limit-1)
	if world.level < limit:
		screen._refresh_maintenance();await frames()
		check(enable.disabled and str(limit) in enable.tooltip_text,"below ScheduleLevelLimit the schedule route is unavailable with a message")
		check(not m.enable_schedule(true,true).get("ok",true) and not m.schedule_enabled(),"enabling below the limit level is refused")
	world.level = maxi(level_before,limit)
	screen._refresh_maintenance();await frames()
	check(not enable.disabled,"schedule return can be enabled at the limit level")
	await click(enable)
	check(m.schedule_enabled() and not m.automatic_enabled() and not m.settings().armed,"touch enables the schedule route; portal policy off")
	# Each option label the screen uses resolves from the original
	# UIStaticTextData_Korean row (no fallback wording on the pack).
	var resolved: Dictionary = {}
	for label_name: String in SCHEDULE.OPTION_LABELS:
		resolved[label_name] = SCHEDULE.option_label(label_name)
		check(not str(resolved[label_name]).is_empty(),"original option label resolved: %s (%s)" % [label_name,SCHEDULE.OPTION_LABELS[label_name]])
	print("SCHEDULE_OPTION_LABELS ",JSON.stringify(resolved))
	var shown: Dictionary = {"ScheduleKeepOnDeath":"keep_on_death","ScheduleAutoRestore":"restore","ScheduleAutoBuy":"buy","ScheduleBuyFirst":"buy_first",
		"ScheduleHelp":"help","ScheduleSaveLifeDesc":"save_life_desc","ScheduleKeepOnDeathDesc":"keep_on_death_desc","ScheduleAutoRestoreDesc":"restore_desc",
		"ScheduleAutoBuyDesc":"buy_desc","ScheduleBuyFirstDesc":"buy_first_desc"}
	for node_name: String in shown:
		var node: Control = screen.find_child(node_name,true,false)
		var text: String = str(node.get("text")) if node != null else ""
		check(node != null and node.visible and not text.is_empty() and text == SCHEDULE.option_label(shown[node_name]),"settings %s shows the original label %s" % [node_name,shown[node_name]])
	var save_life: SpinBox = screen.find_child("ScheduleSaveLifePercent",true,false)
	check(save_life != null and save_life.prefix.begins_with(SCHEDULE.option_label("save_life")) and not SCHEDULE.option_label("save_life").is_empty(),"자동 귀환 control named by the original label")
	hud._close_workspace();await frames()
	# Move to an original hunting ground (the first original AutoSchedule field
	# destination) so the return and the re-entry are distinct places.
	var hunting: Dictionary = {}
	for entry: Dictionary in world.auto_hunting_destinations().get("entries",[]):
		if int(entry.category.ID) == 11 and not entry.destinations.is_empty(): hunting = entry.destinations[0].territory;break
	var moved: bool = false
	if not hunting.is_empty():
		moved = world._aden_play_controller().call("enter_source_land",int(hunting.LandID),[int(hunting.StartX),int(hunting.StartY),int(hunting.EndX),int(hunting.EndY)],world.get_script().get_script_constant_map()["MAP523_ARRIVAL_WAIVE"],{})
		world.current523_aden_play_active = bool(world._aden_play_controller().get("active"))
		await frames()
	freeze()
	var recorded: Dictionary = world.auto_schedule_position()
	print("SCHEDULE_LOOP_HUNTING ",JSON.stringify({"territory":hunting.get("ID",-1),"moved":moved,"position":recorded}))
	check(recorded.get("kind") == "source","hunting position is an original Land cell")
	# Ownership fixtures: the return scroll stack and registered targets.
	var REGIONAL_RETURN = preload("res://scripts/quickslots/regional_return.gd")
	var scroll_key: String = REGIONAL_RETURN.native_key(scroll_id)
	world.inventory[scroll_key] = 3
	world.inventory[blessed] = int(world.inventory.get(blessed,0))+3
	world.inventory[normal] = int(world.inventory.get(normal,0))+2
	world.inventory[sale_name] = int(world.inventory.get(sale_name,0))+3
	check(m.schedule_scroll_key(scroll_id) == scroll_key,"the original Normal return scroll stack is recognised")
	var fillers: Array[String] = []
	var slot: int = 0
	while m.schedule_occupied_slots() < int(definitions.slot_capacity):
		var filler: String = "SCHEDULE_FILL_%03d" % slot
		slot += 1
		world.inventory[filler] = 1;world.item_weight_index[filler] = 0;fillers.append(filler)
	world._update_hud()
	var warehouse_before: Dictionary = world.warehouse.stacks.duplicate(true)
	var bag_before: Dictionary = world.inventory.duplicate(true)
	var gold_before: int = world.gold
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"fill","slots":m.schedule_occupied_slots(),"capacity":definitions.slot_capacity,"fillers":fillers.size(),"overweight":m.schedule_overweight(),"scroll":world.inventory[scroll_key]}))
	world.player.set_auto_enabled(true);await frames()
	# Right after the hunting-ground arrival the existing return owner refuses
	# for the 2 s travel cooldown ("현재 이동 상태에서는 귀환할 수 없습니다."):
	# the schedule waits on that movement state instead of cancelling.
	var block: String = world.auto_schedule_return_block()
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"arrival_state","block":block,"portal_cooldown":world.portal_cooldown,"movement_locked":world.player.movement_locked}))
	if not block.is_empty():
		m.next_automatic_check_ms = 0
		world._run_auto_hunt();await frames()
		check(m.schedule_settings().phase == "idle" and m.schedule_enabled() and not m.schedule_machine.paused and m.schedule_machine.waiting_block == block and int(world.inventory.get(scroll_key,0)) == 3 and world.player.auto_enabled,"transient movement state after arrival: the schedule waits (no cancel, scroll kept)")
		# Let the arrival state clear with the world clock running (AUTO off so
		# hunting frames do not act meanwhile), then hunt again.
		world.player.set_auto_enabled(false)
		check(m.schedule_settings().phase == "idle" and not m.schedule_machine.paused,"AUTO off while waiting (idle phase) does not cancel the schedule")
		world.set_process(true)
		var waited_ms: int = Time.get_ticks_msec()
		while not world.auto_schedule_return_block().is_empty() and Time.get_ticks_msec()-waited_ms < 15000: await process_frame
		freeze()
		print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"arrival_settled","block":world.auto_schedule_return_block(),"waited_ms":Time.get_ticks_msec()-waited_ms}))
		check(world.auto_schedule_return_block().is_empty(),"arrival movement state clears")
		world.player.set_auto_enabled(true);await frames()
	m.next_automatic_check_ms = 0
	world._run_auto_hunt();await frames()
	var schedule: Dictionary = m.schedule_settings()
	var town: Dictionary = world.auto_schedule_position()
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_FULL,"ReturnByFullInventory started the schedule return")
	check(int(world.inventory.get(scroll_key,0)) == 2,"return scroll count -1")
	check(town.get("kind") == "source" and town != recorded and not world.player.auto_enabled,"town arrival through the existing return scroll owner")
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"town","position":town,"message":m.schedule_machine.status}))
	m.next_schedule_step_ms = 0;m.tick();await frames()
	var stacks: Dictionary = world.warehouse.stacks
	var stored: int = int(stacks.get(blessed,0))-int(warehouse_before.get(blessed,0))
	check(m.schedule_settings().phase == "stocked" and stored == int(bag_before[blessed])-2 and stored > 0 and int(world.inventory.get(blessed,0)) == 2,"warehouse stack +N for the registered blessed target")
	check(int(stacks.get(normal,0))-int(warehouse_before.get(normal,0)) == int(bag_before[normal])-1,"registered normal stack deposited down to its keep count")
	check(int(world.inventory.get(sale_name,0)) == 1 and world.gold == gold_before+1000*(int(bag_before[sale_name])-1),"gold +sale of the registered NPC target")
	var unregistered: bool = true
	for filler: String in fillers: unregistered = unregistered and int(world.inventory.get(filler,0)) == 1
	check(unregistered,"unregistered stacks untouched")
	m.next_schedule_step_ms = 0;m.tick();await frames()
	freeze()
	var back: Dictionary = world.auto_schedule_position()
	schedule = m.schedule_settings()
	var near: bool = back.get("kind") == "source" and int(back.get("land_id",-1)) == int(recorded.land_id) and maxi(absi(int(back.cell[0])-int(recorded.cell[0])),absi(int(back.cell[1])-int(recorded.cell[1]))) <= int(world.get_script().get_script_constant_map()["AUTO_SCHEDULE_REENTRY_RADIUS"])
	check(near,"re-entry near the recorded hunting position")
	check(schedule.phase == "idle" and int(schedule.completed_run_id) == int(schedule.run_id) and world.player.auto_enabled,"run completed and AUTO resumed")
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"done","position":back,"recorded":recorded,"auto":world.player.auto_enabled,"run":schedule.run_id}))
	world.player.set_auto_enabled(false)
	for filler: String in fillers: world.inventory.erase(filler);world.item_weight_index.erase(filler)
	await phase2_loops(definitions,scroll_key)
	check(m.disable_schedule().get("ok",false) and not m.schedule_enabled(),"schedule disabled after the loop")
	world.level = level_before

## Diagnostic for a cancelled schedule save: the exact rejection the shared
## save boundary gives now, read from its own validators (the ownership proof
## of current523_native_stack with the bag staged, as every return-scroll
## save stages it; the owner boundary; the check-only save) and the source
## transition the scroll owner recorded.
func save_failure(detail: Dictionary) -> void:
	var staged: Dictionary = {"inventory":world.inventory.duplicate(true)}
	var native: String = preload("res://scripts/loot/current523_native_stack.gd").override_error(world,staged)
	var owner: String = preload("res://scripts/crafting/patch523_owner_transactions.gd").override_error(world,{})
	var check_only: int = int(world._save_game(true,{},{},true))
	var transition: Dictionary = {}
	if world.current523_aden_source_active(): transition = world._aden_play_controller().call("last_source_transition")
	print("SCHEDULE_LOOP_SAVE_FAILURE ",JSON.stringify({"text":detail.get("text",""),"native_stack_proof":native,"owner_boundary":owner,"check_only_save":check_only,"transition":transition}))

## A bag key the schedule can drive to 0 without a direct live edit: the
## count is reached through the existing owners only. A receipted original
## stack erased from `world.inventory` keeps its physical record, so the next
## save that stages the bag (the return scroll's) is refused by the ownership
## proof ("원본 물리 잔량보다 소지 수량이 적습니다") — the #1638 pack failure.
func physical_units(name: String) -> int:
	var total: int = 0
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary and entry.get("name") == name: total += 1
	return total

## Empties the bag of `name` through the existing permanent-delete owner (one
## save per selection with its use-ledger rows). True when the bag is empty.
func delete_through_owner(name: String) -> bool:
	var DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
	for _attempt: int in range(64):
		if int(world.inventory.get(name,0)) <= 0: return true
		var references: Array[String] = [name]
		for uid: Variant in world.item_instances:
			var entry: Variant = world.item_instances[uid]
			if entry is Dictionary and entry.get("name") == name: references.append(name+"@@@"+str(uid))
		var removed: bool = false
		for reference: String in references:
			var quoted: Dictionary = DELETE.quote(world,reference)
			if not quoted.get("ok",false): continue
			var result: Dictionary = DELETE.commit(world,quoted,int(quoted.maximum))
			print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"buy_fixture_delete","reference":reference,"quantity":int(quoted.maximum),"ok":result.get("ok",false),"message":result.get("message","")}))
			if result.get("ok",false):
				removed = true
				break
		if not removed: return false
	return int(world.inventory.get(name,0)) <= 0

## Waits (world clock running, AUTO off) until the existing return owner's
## transient arrival state clears, then switches AUTO back on.
func settle_arrival(label: String) -> void:
	var block: String = world.auto_schedule_return_block()
	if block.is_empty(): return
	world.player.set_auto_enabled(false)
	world.set_process(true)
	var waited_ms: int = Time.get_ticks_msec()
	while not world.auto_schedule_return_block().is_empty() and Time.get_ticks_msec()-waited_ms < 15000: await process_frame
	freeze()
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":label+"_arrival_settled","block":block,"after":world.auto_schedule_return_block(),"waited_ms":Time.get_ticks_msec()-waited_ms}))
	check(world.auto_schedule_return_block().is_empty(),label+": arrival movement state clears")

## Phase (a)-2 on the original map: the report rows and option labels the
## pack holds (evidence), then one ReturnBySaveLife loop and one auto-buy
## (ReturnByLackItems → BuyMerchant) loop. The HP value, the HP percent, the
## adena and the bought item's starting count are test fixtures; every rule
## value and text is read from the pack.
func phase2_loops(definitions: Dictionary, scroll_key: String) -> void:
	var auto = world.inventory_automation
	var m = auto.maintenance
	var SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
	var SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
	for name: String in SCHEDULE.PHASE2_REPORTS:
		var report: Dictionary = definitions.reports.get(name,{})
		print("SCHEDULE_LOOP_REPORT ",JSON.stringify({"name":name,"id":report.get("id",-1),"text":report.get("text",""),"source":report.get("source","")}))
	for feature: String in SCHEDULE.FEATURES: print("SCHEDULE_LOOP_FEATURE ",JSON.stringify({"feature":feature,"available":SCHEDULE.feature(definitions,feature)}))
	print("SCHEDULE_LOOP_CONSTANTS ",JSON.stringify({"auto_buy_max":definitions.get("auto_buy_max",0),"auto_return_item":definitions.get("auto_return_item",{}),"return_item_cost_limit":definitions.get("return_item_cost_limit",{}),"free_restore_remaining":m.schedule_free_restore_remaining()}))
	# Evidence for pinning the original option labels (미해석 keys).
	var labels: Array = []
	for row: Dictionary in SOURCE.rows("UIStaticTextData_Korean"):
		if str(row.get("TextDesc","")).to_upper().begins_with("SCHEDULE_TAP_OPTION"): labels.append(row)
	print("SCHEDULE_OPTION_UI_TEXT ",JSON.stringify({"rows":labels.size(),"sample":labels.slice(0,60)}))
	check(SCHEDULE.feature(definitions,"save_life") and SCHEDULE.feature(definitions,"buy"),"ReturnBySaveLife / CancelBySaveLife and BuyMerchant / ReturnByLackItems rows and AutoBuyMaxCount read from the pack")
	# --- ReturnBySaveLife -------------------------------------------------------
	check(m.schedule_set_options({"save_life_percent":50}).get("ok",false),"자동 귀환 HP percent saved")
	var recorded: Dictionary = world.auto_schedule_position()
	world.player.set_auto_enabled(true);await frames()
	await settle_arrival("save_life")
	world.player.set_auto_enabled(true);await frames()
	var scrolls: int = int(world.inventory.get(scroll_key,0))
	var maximum: int = int(world._effective_max_hp())
	world.hp = maxi(1,int(maximum*0.4))
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"save_life_hp","hp":world.hp,"max_hp":maximum,"percent":50,"scroll":scrolls}))
	m.next_automatic_check_ms = 0
	world._run_auto_hunt();await frames()
	var schedule: Dictionary = m.schedule_settings()
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_SAVE_LIFE,"ReturnBySaveLife started the schedule return")
	check(int(world.inventory.get(scroll_key,0)) == scrolls-1 and world.auto_schedule_position() != recorded,"low HP: return scroll -1 and town arrival")
	m.next_schedule_step_ms = 0;m.tick();await frames()
	m.next_schedule_step_ms = 0;m.tick();await frames()
	check(m.schedule_settings().phase == "stocked" and m.schedule_machine.last_step == "heal_wait","re-entry waits while HP stays at or below the percent")
	world.hp = maximum
	m.next_schedule_step_ms = 0;m.tick();await frames()
	freeze()
	schedule = m.schedule_settings()
	check(schedule.phase == "idle" and world.player.auto_enabled and int(world.auto_schedule_position().get("land_id",-1)) == int(recorded.get("land_id",-2)),"healed: re-entry to the recorded Land and AUTO")
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"save_life_done","position":world.auto_schedule_position(),"recorded":recorded,"run":schedule.run_id}))
	world.player.set_auto_enabled(false)
	check(m.schedule_set_options({"save_life_percent":0}).get("ok",false),"자동 귀환 off again")
	# --- 자동 구매 - 잡화상 ------------------------------------------------------
	var candidates: Array = m.schedule_buy_candidates()
	print("SCHEDULE_LOOP_BUY_CANDIDATES ",JSON.stringify({"count":candidates.size(),"sample":candidates.slice(0,20)}))
	check(not candidates.is_empty(),"general-store goods the existing quote accepts are listed")
	# Prefer goods the bag does not hold (count already 0, nothing edited);
	# otherwise the held stack leaves through the existing delete owner. The
	# bag is never edited directly (see physical_units).
	var chosen: Dictionary = {}
	for entry: Dictionary in candidates:
		if int(entry.item_class_id) == int(definitions.scroll_id): continue
		if chosen.is_empty(): chosen = entry
		if int(world.inventory.get(str(entry.key),0)) <= 0 and physical_units(str(entry.key)) == 0:
			chosen = entry
			break
	if chosen.is_empty(): return
	var held: int = int(world.inventory.get(str(chosen.key),0))
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"buy_fixture","item":chosen,"held":held,"physical":physical_units(str(chosen.key))}))
	if held > 0: check(delete_through_owner(str(chosen.key)),"registered item emptied through the existing delete owner")
	var registered: Dictionary = m.schedule_register_buy(int(chosen.item_class_id),2,chosen)
	check(registered.get("ok",false),"auto-buy registration of "+str(chosen.key))
	check(m.schedule_set_options({"buy":true}).get("ok",false),"자동 구매 on")
	var gold_before: int = world.gold
	scrolls = int(world.inventory.get(scroll_key,0))
	world.player.set_auto_enabled(true);await frames()
	await settle_arrival("buy")
	world.player.set_auto_enabled(true);await frames()
	m.next_automatic_check_ms = 0
	world._run_auto_hunt();await frames()
	schedule = m.schedule_settings()
	check(schedule.phase == "returned" and schedule.report == SCHEDULE.RETURN_LACK_ITEMS and int(world.inventory.get(scroll_key,0)) == scrolls-1,"ReturnByLackItems: registered item at 0 returns with the scroll")
	m.next_schedule_step_ms = 0;m.tick();await frames()
	m.next_schedule_step_ms = 0;m.tick();await frames()
	freeze()
	schedule = m.schedule_settings()
	var owned: int = int(world.inventory.get(str(chosen.key),0))
	print("SCHEDULE_LOOP_STEP ",JSON.stringify({"step":"buy_done","item":chosen,"owned":owned,"gold_spent":gold_before-world.gold,"phase":schedule.phase,"report":schedule.report,"status":m.schedule_machine.status}))
	var bundle: int=int(chosen.get("bundle",1))
	check(owned>=2 and owned<2+bundle and owned%bundle==0 and world.gold < gold_before,"BuyMerchant buys the fewest whole lots covering the target")
	check(schedule.phase == "idle" and world.player.auto_enabled,"buy then re-entry and AUTO")
	world.player.set_auto_enabled(false)
	check(m.schedule_set_options({"buy":false}).get("ok",false) and m.schedule_unregister_buy(int(chosen.item_class_id)).get("ok",false),"auto-buy off and unregistered")
