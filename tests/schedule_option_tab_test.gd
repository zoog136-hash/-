extends SceneTree
## The original 스케줄 window's 옵션 tab bindings
## (source_schedule_option_bindings.gd) over the existing schedule return
## options (inventory_maintenance schedule_* API), no pack needed.
## The Schedule_All / Schedule_Tap_Option trees below are SYNTHETIC fixtures
## (widget names spelled from the UIStaticTextData_Korean TextDesc paths in
## SCHEDULE.OPTION_LABELS, in another letter case on purpose): they prove the
## name resolution and the option state <-> maintenance API binding, not the
## original layout. The original layout, texts and widgets are checked on
## actual Main by schedule_option_tab_main_test.gd with the pack.
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const OPTION = preload("res://scripts/ui/original_ui/source_schedule_option_bindings.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_schedule_window.gd")
const SRT = preload("res://tests/schedule_return_test.gd")
var checks: int = 0
var failures: Array[String] = []

class World extends SRT.Host:
	var inventory_automation

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("SCHEDULE_OPTION_TAB_FAIL: "+label)

func _initialize() -> void: call_deferred("run")

static func node(kind: String, name: String, children: Array = [], extra: Dictionary = {}) -> Dictionary:
	var options: Dictionary = {"widgetOptions":{"name":name}}
	options.merge(extra,true)
	return {"classname":kind,"options":options,"children":children}

static func state_buttons(disabled: bool = true) -> Array:
	var buttons: Array = [node("Button","Btn_On",[node("Text","Label_1"),node("Text","Label_2")]),node("Button","Btn_Off",[node("Text","Label_1"),node("Text","Label_2")])]
	if disabled: buttons.append(node("Button","Btn_Disabled",[node("Text","Label")]))
	return buttons

## Synthetic Schedule_Tap_Option tree (see the header).
static func option_tree() -> Dictionary:
	var teleport: Array = state_buttons()
	teleport.append(node("Slider","Slider_Hp",[],{"percent":30}))
	teleport.append(node("Button","Btn_Plus"))
	teleport.append(node("Button","Btn_Minus"))
	teleport.append(node("Text","Label_Percent",[],{"text":"30%"}))
	teleport.append(node("Button","Btn_Unknown"))
	var left: Dictionary = node("ListView","ListView_L",[node("Panel","Panel_AutoTeleport",teleport),node("Panel","Panel_Consumable",state_buttons()),node("Panel","Panel_MaintainSchedule",state_buttons())])
	var right: Dictionary = node("ListView","ListView_R",[node("Panel","Panel_Restore",state_buttons()),node("Panel","Panel_Storage",state_buttons()),node("Panel","Panel_Sell",state_buttons()),
		node("Panel","Panel_Buy_Magic",state_buttons(false)),node("Panel","Panel_Buy_Item",state_buttons())])
	return {"children":[node("Node","Nd_Option",[left,right,node("Button","Btn_Tooltip")]),node("Text","Label_Title")]}

static func root_tree() -> Dictionary:
	return {"children":[node("Node","Nd_TabMenu",[node("Button","Btn_Option_Off")]),
		node("ProjectNode","Schedule_Tap_Hunt",[],{"fileName":"Schedule/Schedule_Tap_Hunt.csb"}),
		node("ProjectNode","Schedule_Tap_Option",[],{"fileName":"Schedule/Schedule_Tap_Option.csb"})]}

## Synthetic UIStaticTextData_Korean projection (TextDesc upper case -> Text).
static func fixture_texts() -> Dictionary:
	var texts: Dictionary = {}
	for name: String in SCHEDULE.OPTION_LABELS: texts[str(SCHEDULE.OPTION_LABELS[name]).to_upper()] = "fixture "+name
	texts[str(SCHEDULE.OPTION_LABELS.save_life_desc).to_upper()] = "fixture HP {0}% 이하 귀환"
	texts["SCHEDULE_TAP_OPTION\\ND_OPTION\\LISTVIEW_R\\PANEL_STORAGE\\BTN_DISABLED\\LABEL"] = "fixture storage disabled"
	texts["SCHEDULE_TAP_OPTION\\ND_OPTION\\LISTVIEW_R\\PANEL_SELL\\BTN_DISABLED\\LABEL"] = "fixture sell disabled"
	texts["SCHEDULE_TAP_OPTION\\LABEL_TITLE"] = "fixture title"
	return texts

func definitions() -> Dictionary:
	var rows: Array = []
	var id: int = 700
	for name: String in SCHEDULE.REPORTS+SCHEDULE.PHASE2_REPORTS:
		id += 1
		rows.append({"ID":id,"Name":name,"Desc":0,"Message":"fixture "+name})
	return {"ok":true,"scroll_id":9001,"limit_level":30,"slot_capacity":4,"reports":SCHEDULE.report_rows_from(rows,func(_id: int) -> String: return ""),"auto_buy_max":2}

func setup(targets: bool) -> Array:
	var host := World.new()
	host.hud.free();host.hud = SRT.RecordingHud.new()
	root.add_child(host)
	var auto = AUTO.new();auto.configure(host)
	auto.source_rules.document = {}
	var m = SRT.Maintenance.new();m.configure(auto);auto.maintenance = m
	host.inventory_automation = auto
	m.schedule_definitions_override = definitions()
	host.inventory[SRT.SCROLL] = 3
	if targets: check(auto.set_target("deposit","HP 물약","",true,7).ok and auto.set_target("sell","HP 물약","",true,2).ok,"deposit and sell targets registered")
	var window = WINDOW.new()
	window._hud = weakref(host.hud)
	return [host,auto,m,window]

func run() -> void:
	layout_resolution()
	binding_round_trip()
	unavailable_states()
	print("SCHEDULE_OPTION_TAB: %d checks, %d failures" % [checks,failures.size()])
	print("SCHEDULE_OPTION_TAB_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func layout_resolution() -> void:
	var tabs: Dictionary = OPTION.locate_tabs(root_tree())
	check(tabs.ok and tabs.option.name == "Schedule_Tap_Option" and tabs.option.member == OPTION.MEMBER and tabs.hunt.name == "Schedule_Tap_Hunt","the option and hunt tab ProjectNodes are found by their original member: "+str(tabs))
	check(not OPTION.locate_tabs({"children":[node("ProjectNode","Schedule_Tap_Hunt",[],{"fileName":"Schedule/Schedule_Tap_Hunt.csb"})]}).ok,"no option ProjectNode: no option tab (the window keeps the 자동사냥 panel route)")
	var layout: Dictionary = OPTION.resolve(option_tree())
	check(layout.ok and layout.missing.is_empty() and layout.panels.size() == OPTION.PANELS.size(),"every original option panel resolves: "+str(layout.missing))
	var teleport: Dictionary = layout.panels.save_life
	check(teleport.path == "Nd_Option/ListView_L/Panel_AutoTeleport" and teleport.states == {"on":teleport.path+"/Btn_On","off":teleport.path+"/Btn_Off","disabled":teleport.path+"/Btn_Disabled"},"PANEL_AUTOTELEPORT ON/OFF/DISABLED widgets: "+str(teleport.states))
	check(teleport.sliders == [teleport.path+"/Slider_Hp"] and int(teleport.slider_percent) == 30 and teleport.steps.size() == 2 and teleport.values.size() == 1 and teleport.inert == [teleport.path+"/Btn_Unknown"],"HP % control widgets (slider, +/- and value) and the unknown button left inert: "+str(teleport))
	check(not layout.panels.buy_magic.states.has("disabled") and layout.helps == ["Nd_Option/Btn_Tooltip"],"a panel without BTN_DISABLED and the help button are recorded")
	var texts: Dictionary = OPTION.original_texts(option_tree(),OPTION.MEMBER,fixture_texts())
	check(texts.get("Nd_Option/ListView_L/Panel_AutoTeleport/Btn_Off/Label_1") == "fixture save_life" and texts.get("Label_Title") == "fixture title" and not texts.has("Nd_Option/ListView_L/Panel_AutoTeleport/Label_Percent"),"Text widgets resolve their TextDesc rows: "+str(texts.size()))
	check(OPTION.help_page() == 2,"the help text's PANEL_3 is help page 3")

func rule(spec: Dictionary, layout: Dictionary, option: String, state: String) -> Dictionary:
	return spec.get("Schedule_Tap_Option/"+str(layout.panels[option].states.get(state,"")),{})

func binding_round_trip() -> void:
	var parts: Array = setup(true)
	var host = parts[0]; var auto = parts[1]; var m = parts[2]; var window = parts[3]
	var layout: Dictionary = OPTION.resolve(option_tree())
	var texts: Dictionary = fixture_texts()
	var states: Dictionary = OPTION.states(m)
	check(states.save_life.available and not states.save_life.value and states.deposit.available and states.deposit.value and states.sell.value,"fresh save: 자동 귀환 off, 자동 보관/판매 on with targets")
	check(not states.buy_magic.available and states.buy_magic.reason == OPTION.UNRESOLVED_MAGIC,"마법 주문서 상인 auto-buy is unavailable (미해석)")
	var spec: Dictionary = OPTION.spec(layout,states,"Schedule_Tap_Option/",window,texts)
	check(rule(spec,layout,"save_life","off").visible == true and rule(spec,layout,"save_life","on").visible == false and rule(spec,layout,"save_life","disabled").visible == false,"OFF shown for 자동 귀환 off")
	check(spec["Schedule_Tap_Option/Nd_Option/ListView_L/Panel_AutoTeleport/Btn_Off/Label_1"].text == "fixture save_life" and spec["Schedule_Tap_Option/Label_Title"].text == "fixture title","original texts bound to their widgets")
	check(rule(spec,layout,"buy_magic","off").get("displaystate") == false and rule(spec,layout,"buy_magic","off").visible == true and rule(spec,layout,"buy_magic","on").visible == false,"BUY_MAGIC without BTN_DISABLED: OFF in its disabled display state")
	# Each implemented option, toggled through the widget's bound action.
	var saved: Dictionary = {}
	for option: String in ["buy_first","keep_on_death","restore","buy"]:
		var before: bool = bool(m.schedule_settings()[option])
		rule(OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts),layout,option,"on" if before else "off").activate.call()
		check(bool(m.schedule_settings()[option]) == not before,option+": the widget toggles maintenance.schedule_settings()")
		var after: Dictionary = OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts)
		check(rule(after,layout,option,"on").visible == not before and rule(after,layout,option,"off").visible == before,option+": ON/OFF follow the saved value")
	for option: String in ["deposit","sell"]:
		rule(OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts),layout,option,"on").activate.call()
		check(not bool(m.schedule_settings()[option]),option+": the widget turns the town step off through schedule_set_stock")
	check(m.enable_schedule(true,false).ok,"schedule on (deposit only)")
	rule(OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts),layout,"deposit","on").activate.call()
	check(bool(m.schedule_settings().deposit) and not host.hud.messages.is_empty() and host.hud.messages[-1] == "보관 또는 판매를 선택해 주세요","an enabled schedule keeps one of 보관/판매 (refusal shown)")
	check(m.disable_schedule().ok,"schedule off again")
	# 자동 귀환: OFF -> ON at the default percent, slider and +/- set the percent.
	rule(OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts),layout,"save_life","off").activate.call()
	check(int(m.schedule_settings().save_life_percent) == OPTION.DEFAULT_PERCENT,"자동 귀환 ON at the default percent without an authored slider in the pack")
	spec = OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts)
	var teleport: Dictionary = layout.panels.save_life
	spec["Schedule_Tap_Option/"+str(teleport.sliders[0])].activate.call(72.4)
	check(int(m.schedule_settings().save_life_percent) == 72,"the Slider sets the HP percent")
	spec = OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts)
	for step: Dictionary in teleport.steps:
		if int(step.delta) < 0: spec["Schedule_Tap_Option/"+str(step.path)].activate.call()
	check(int(m.schedule_settings().save_life_percent) == 72-OPTION.STEP_PERCENT,"the minus button steps the HP percent")
	spec = OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts)
	check(spec["Schedule_Tap_Option/"+str(teleport.values[0].path)].text == "%d%%" % (72-OPTION.STEP_PERCENT) and float(spec["Schedule_Tap_Option/"+str(teleport.sliders[0])].percent) == 72.0-OPTION.STEP_PERCENT,"value widget and slider show the saved percent")
	check(spec["Schedule_Tap_Option/"+teleport.path+"/Btn_On/Label_2"].text == "fixture HP %d%% 이하 귀환" % (72-OPTION.STEP_PERCENT),"the original description's placeholder shows the percent")
	check(rule(spec,layout,"save_life","on").visible == true,"ON shown for 자동 귀환 on")
	rule(spec,layout,"save_life","on").activate.call()
	check(int(m.schedule_settings().save_life_percent) == 0,"ON tap turns 자동 귀환 off")
	# Single source of truth: the TWILIGHT settings screen's API edits are what
	# the tab shows next.
	check(m.schedule_set_options({"save_life_percent":40,"restore":true}).ok,"settings screen API saves")
	var shown: Dictionary = OPTION.states(m)
	check(shown.save_life.percent == 40 and shown.restore.value,"the tab reads the same saved options")
	# The saved options survive a save round trip.
	saved = host.saved.get(auto.KEY,{})
	var expected: Dictionary = m.schedule_settings()
	var reloaded = AUTO.new();reloaded.configure(host)
	reloaded.restore(JSON.parse_string(JSON.stringify(saved)))
	var restored: Dictionary = reloaded.maintenance.schedule_settings()
	var same: bool = true
	for key: String in ["save_life_percent","keep_on_death","restore","buy","buy_first","deposit","sell"]:
		if str(restored.get(key)) != str(expected.get(key)) and not (restored.get(key) is float and int(restored.get(key)) == int(expected.get(key))): same = false
	check(same,"options survive the save round trip: "+JSON.stringify(restored))
	# A run in progress locks the options (the API's own refusal).
	var running: Dictionary = m.schedule_settings();running.merge({"enabled":true,"phase":"returned","run_id":1,"record":{"kind":"map","map_id":"m","position":[1,2]}},true)
	check(m.schedule_save(running),"fixture run in progress")
	rule(OPTION.spec(layout,OPTION.states(m),"Schedule_Tap_Option/",window,texts),layout,"keep_on_death","off" if not m.schedule_settings().keep_on_death else "on").activate.call()
	check(host.hud.messages[-1] == "스케줄 진행 중에는 옵션을 바꿀 수 없습니다" and OPTION.states(m).keep_on_death.locked,"a run in progress refuses the change")
	for line: Dictionary in OPTION.describe(layout,OPTION.states(m),texts): print("SCHEDULE_OPTION_TAB_FIXTURE ",JSON.stringify(line))
	host.queue_free()

func unavailable_states() -> void:
	var parts: Array = setup(false)
	var host = parts[0]; var m = parts[2]; var window = parts[3]
	var layout: Dictionary = OPTION.resolve(option_tree())
	var states: Dictionary = OPTION.states(m)
	check(not states.deposit.available and not states.sell.available,"no registered targets: 자동 보관/판매 unavailable")
	var spec: Dictionary = OPTION.spec(layout,states,"Schedule_Tap_Option/",window,fixture_texts())
	check(rule(spec,layout,"deposit","disabled").visible == true and rule(spec,layout,"deposit","on").visible == false and rule(spec,layout,"deposit","off").visible == false,"Storage shows its original BTN_DISABLED")
	rule(spec,layout,"deposit","disabled").activate.call()
	check(not host.hud.messages.is_empty() and host.hud.messages[-1] == states.deposit.reason and bool(m.schedule_settings().deposit),"a disabled tap shows the reason and saves nothing")
	host.inventory.erase(SRT.SCROLL)
	check(not OPTION.states(m).save_life.available and not OPTION.toggle(m,"save_life").ok and int(m.schedule_settings().save_life_percent) == 0,"no return scroll: 자동 귀환 unavailable")
	m.schedule_definitions_override = {"ok":false,"reason":"원본 정의 미설치"}
	states = OPTION.states(m)
	var off: Array = []
	for option: String in ["save_life","buy_first","keep_on_death","restore","buy","buy_magic"]:
		if not states[option].available: off.append(option)
	check(off.size() == 6 and states.restore.reason == "원본 정의 미설치","without the original report rows every schedule option is unavailable: "+str(off))
	check(not OPTION.toggle(m,"restore").ok and not bool(m.schedule_settings().restore),"an unavailable option is not saved")
	# Without a pack the window has no option tab layout.
	check(not window.option_layout().ok and window.option_report().is_empty(),"no pack: no option tab (clean degrade)")
	host.queue_free()
