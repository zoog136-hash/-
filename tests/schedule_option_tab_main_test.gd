extends SceneTree
## The original 스케줄 window's 옵션 tab (Schedule_Tap_Option) on actual Main.
## Pack-free: the option panels the binding knows are exactly the panels of
## the pinned original option text keys (SCHEDULE.OPTION_LABELS), and a window
## without the UI pack has no option tab (the 옵션 button keeps the 자동사냥
## panel route).
## With --source523-pack (actual Main, the installed UI pack): 자동사냥 opens
## the original Schedule window, 옵션 shows Schedule_Tap_Option resolved from
## the pack, every implemented option is switched through its original
## widget's bound action and maintenance.schedule_settings() follows, the
## shown ON / OFF / DISABLED widget follows the saved value, Storage / Sell
## show their original disabled state without registered targets, BUY_MAGIC
## stays disabled (미해석), the help opens the original tooltip, and the
## options survive a save and reload. One SCHEDULE_OPTION_TAB line per panel
## prints its resolved original widgets, texts and state.
## Fixtures (not original values): the return scroll stack added to the bag
## and the registered deposit / sell targets.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const OPTION=preload("res://scripts/ui/original_ui/source_schedule_option_bindings.gd")
const SCHEDULE=preload("res://scripts/warehouse/schedule_return.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_schedule_window.gd")
const REGIONAL_RETURN=preload("res://scripts/quickslots/regional_return.gd")
const IMPLEMENTED: Array[String]=["save_life","buy_first","keep_on_death","restore","deposit","sell","buy"]
const SAVED_KEYS: Array[String]=["save_life_percent","buy_first","keep_on_death","restore","deposit","sell","buy"]
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SCHEDULE_OPTION_TAB_MAIN_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int=3) -> void:
	for _i: int in range(count):await process_frame

func _pack_free() -> void:
	var panels: Array=[]
	for name: String in SCHEDULE.OPTION_LABELS:
		for part: String in str(SCHEDULE.OPTION_LABELS[name]).split("\\"):
			if part.begins_with("PANEL_") and not part.trim_prefix("PANEL_").is_valid_int():
				if part not in panels:panels.append(part)
	var unknown: Array=panels.filter(func(part: String) -> bool: return not OPTION.PANELS.has(part))
	check(unknown.is_empty(),"every pinned option text panel has a binding: "+str(unknown))
	check(OPTION.PANELS.size()==8 and OPTION.PANELS.PANEL_BUY_MAGIC=="buy_magic","the eight original option panels, BUY_MAGIC kept as an unavailable panel")
	var window=WINDOW.new()
	check(not window.option_layout().get("ok",true) and window.option_report().is_empty(),"no UI pack: no option tab")

func _run() -> void:
	_pack_free()
	var ran: bool=false
	var required: bool=Array(OS.get_cmdline_user_args()).any(func(value: String) -> bool: return value.begins_with("--source523-pack="))
	if PRESENCE.definitions():
		var world: Node=load("res://Main.tscn").instantiate()
		root.add_child(world)
		check(QA.enter_game(world),"actual Main entry")
		await QA.wait_for_aden_source(self,world)
		world.save_timer=-100000
		var hud: Node=world.hud
		var controller: Object=hud.original_main_ui_controller
		if controller!=null or required:
			ran=await _main(world,hud,controller)
		world.queue_free()
		await process_frame
	print("SCHEDULE_OPTION_TAB_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original Schedule window option tab on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The window's mounted widget at option-member `path` is visible (null when
## it is not mounted).
func _shown(window: Object, path: String) -> Variant:
	var located: Dictionary=window._locate(window._scene,window._out,str(window.option_layout().tabs.option.name)+"/"+path)
	if not located.get("ok",false):return null
	var node: Variant=located.player.source_nodes.get(located.offset)
	return (node as Node2D).visible if node is Node2D else null

func _report(window: Object, step: String) -> void:
	for line: Dictionary in window.option_report():
		line["step"]=step
		var shown: Dictionary={}
		for state: String in line.widgets:shown[state]=_shown(window,str(line.widgets[state]))
		line["mounted_visible"]=shown
		print("SCHEDULE_OPTION_TAB ",JSON.stringify(line))

## The panel's mounted widgets match its shown state.
func _check_display(window: Object, option: String, label: String) -> void:
	var entry: Dictionary=window.option_layout().panels.get(option,{})
	var state: Dictionary=window._option_states().get(option,{})
	var display: String=OPTION.shown(state)
	if entry.is_empty():
		check(false,label+": panel "+option+" is in the original layout")
		return
	var widgets: Dictionary=entry.states
	var expected: String=display if widgets.has(display) else "off"
	var seen: Dictionary={}
	for name: String in widgets:seen[name]=_shown(window,str(widgets[name]))
	var ok: bool=seen.get(expected)==true
	for name: String in seen:
		if name!=expected and seen[name]!=false:ok=false
	check(ok,"%s: %s shows %s (%s)" % [label,option,expected,JSON.stringify(seen)])

func _activate(window: Object, option: String) -> Dictionary:
	var entry: Dictionary=window.option_layout().panels.get(option,{})
	var display: String=OPTION.shown(window._option_states().get(option,{}))
	var path: String=str(entry.get("states",{}).get(display,entry.get("states",{}).get("off","")))
	var rule: Variant=window._option_spec().get(str(window.option_layout().tabs.option.name)+"/"+path)
	if not rule is Dictionary or not (rule as Dictionary).get("activate") is Callable:return {"ok":false,"reason":"no bound widget "+path}
	var result: Variant=(rule.activate as Callable).call()
	return result if result is Dictionary else {"ok":true}

func _register(auto: Object, mode: String) -> bool:
	for name: Variant in auto.world.inventory.keys():
		if int(auto.world.inventory[name])<=0 or str(name)=="아데나":continue
		if auto.set_target(mode,str(name),"",true,0).get("ok",false):return true
	return false

func _main(world: Node, hud: Node, controller: Object) -> bool:
	var auto: Object=world.inventory_automation
	var m: Object=auto.maintenance
	var definitions: Dictionary=m.schedule_definitions()
	check(definitions.get("ok",false),"original schedule definitions read: "+str(definitions.get("reason","")))
	# Fixtures: the original Normal return scroll stack, no deposit/sell target.
	if definitions.get("ok",false):world.inventory[REGIONAL_RETURN.native_key(int(definitions.scroll_id))]=3
	auto.clear("deposit")
	auto.clear("sell")
	hud.open_schedule()
	await frames()
	var window: Object=controller.feature_window("schedule") if controller!=null else null
	var opened: bool=window!=null and window.is_open()
	check(opened,"자동사냥 opens the original Schedule window: "+str(hud.original_main_ui_status.get("schedule_window",{})).left(300))
	if not opened:return false
	var layout: Dictionary=window.option_layout()
	print("SCHEDULE_OPTION_TAB_LAYOUT ",JSON.stringify({"ok":layout.get("ok",false),"code":layout.get("code",""),"tabs":layout.get("tabs",{}),"missing":layout.get("missing",[]),"helps":layout.get("helps",[]),"texts":layout.get("texts",[]).size()}))
	check(layout.get("ok",false) and (layout.get("missing",[]) as Array).is_empty(),"Schedule_Tap_Option resolves every original option panel from the pack: "+str(layout.get("code",""))+" missing "+str(layout.get("missing",[])))
	if not layout.get("ok",false):return false
	var shown: Dictionary=window._options()
	await frames()
	check(window.tab=="option" and window.is_open() and str(window.last_result.get("filled",{}).get("tab",""))=="option","옵션 shows the original option tab: "+str(shown).left(300))
	if window.tab!="option" or not window.is_open():return false
	_report(window,"opened")
	var texts: Dictionary=SCHEDULE.option_texts()
	# Storage / Sell without registered targets: the original disabled state.
	for option: String in ["deposit","sell"]:
		var state: Dictionary=window._option_states()[option]
		check(not state.available,option+": unavailable without registered targets")
		var label: String=OPTION.disabled_text(texts,"PANEL_STORAGE" if option=="deposit" else "PANEL_SELL")
		check(label.is_empty() or str(state.reason)==label,option+": reason is the original disabled label "+label)
		_check_display(window,option,"no targets")
	check(_register(auto,"deposit") and _register(auto,"sell"),"deposit and sell targets registered (fixture)")
	window.refresh()
	await frames()
	# BUY_MAGIC: 미해석, always unavailable.
	check(not window._option_states().buy_magic.available,"BUY_MAGIC unavailable")
	_check_display(window,"buy_magic","미해석")
	var before_magic: Dictionary=m.schedule_settings()
	_activate(window,"buy_magic")
	check(m.schedule_settings()==before_magic,"a BUY_MAGIC tap saves nothing")
	# Each implemented option, switched through its original widget.
	for option: String in IMPLEMENTED:
		var state: Dictionary=window._option_states()[option]
		check(state.available,option+": available on actual Main ("+str(state.reason)+")")
		if not state.available:
			_check_display(window,option,"unavailable")
			continue
		for pass_index: int in range(2):
			var value: bool=bool(window._option_states()[option].value)
			var result: Dictionary=_activate(window,option)
			await frames(1)
			var now: Dictionary=window._option_states()[option]
			check(result.get("ok",false) and bool(now.value)==not value,"%s: widget switches the option %s -> %s (%s)" % [option,str(value),str(now.value),str(result.get("reason",""))])
			_check_display(window,option,"after switch %d" % pass_index)
		print("SCHEDULE_OPTION_TAB_SWITCHED ",JSON.stringify({"option":option,"settings":m.schedule_settings()}))
	# 자동 귀환 HP %: the original slider / step widgets when the layout has them.
	var teleport: Dictionary=layout.panels.get("save_life",{})
	var base: String=str(layout.tabs.option.name)+"/"
	if window._option_states().save_life.available:
		if int(m.schedule_settings().save_life_percent)==0:_activate(window,"save_life")
		for path: String in teleport.get("sliders",[]):
			window._option_spec()[base+path].activate.call(35.0)
			check(int(m.schedule_settings().save_life_percent)==35,"the original slider sets the HP percent")
		for step: Dictionary in teleport.get("steps",[]):
			var percent: int=int(m.schedule_settings().save_life_percent)
			window._option_spec()[base+str(step.path)].activate.call()
			check(int(m.schedule_settings().save_life_percent)==clampi(percent+int(step.delta),0,100),"the original %s step changes the HP percent" % str(step.path))
		print("SCHEDULE_OPTION_TAB_PERCENT ",JSON.stringify({"sliders":teleport.get("sliders",[]),"steps":teleport.get("steps",[]),"values":teleport.get("values",[]),"percent":m.schedule_settings().save_life_percent}))
	# Leave a distinct set for the reload: 자동 귀환 on, the rest flipped.
	if int(m.schedule_settings().save_life_percent)==0 and window._option_states().save_life.available:_activate(window,"save_life")
	for option: String in ["keep_on_death","restore"]:
		if not bool(m.schedule_settings()[option]) and window._option_states()[option].available:_activate(window,option)
	await frames(1)
	_report(window,"switched")
	# Help: the original tooltip with its original texts.
	var help: Dictionary=window._option_help()
	print("SCHEDULE_OPTION_TAB_HELP ",JSON.stringify({"result":help,"text":SCHEDULE.option_label("help"),"page":OPTION.help_page()}))
	check(help.get("handled",false) or not SCHEDULE.option_label("help").is_empty(),"help shows the original tooltip or its original text")
	if window._help_box!=null:window._help_box.close()
	# Save and reload: the options are the saved maintenance state.
	var expected: Dictionary=m.schedule_settings()
	check(world._save_game(true)==OK,"save")
	auto.restore({})
	world._load_game(true)
	await frames()
	var restored: Dictionary=world.inventory_automation.maintenance.schedule_settings()
	var same: Array=[]
	for key: String in SAVED_KEYS:
		if str(restored.get(key))!=str(expected.get(key)) and not ((restored.get(key) is float or restored.get(key) is int) and int(restored.get(key))==int(expected.get(key))):same.append(key)
	check(same.is_empty(),"options survive save and reload: "+JSON.stringify({"expected":expected,"restored":restored}))
	window.refresh()
	await frames()
	for option: String in IMPLEMENTED:_check_display(window,option,"after reload")
	_report(window,"reloaded")
	window._tab("hunt")
	await frames()
	check(window.tab=="hunt" and window.is_open() and int(window.last_result.get("filled",{}).get("grounds",-1))>=0,"사냥터 tab back: "+str(window.last_result).left(200))
	window.close()
	hud.call("_close_workspace")
	return true
