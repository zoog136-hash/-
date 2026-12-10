extends RefCounted
## The original 523 스케줄 window's 옵션 tab (Schedule_Tap_Option) over the
## existing schedule return options (inventory_maintenance schedule_* API, the
## same saved state the TWILIGHT settings screen edits: no second copy).
##
## The layout is read from the original UI pack, never assumed: the option
## panels are found by their original widget names, which are the
## UIStaticTextData_Korean TextDesc paths (SCHEDULE.OPTION_LABELS) compared
## case-insensitively, and every Text widget whose TextDesc row exists shows
## that row's original text. Panel -> option:
## - PANEL_AUTOTELEPORT: 자동 귀환 (save_life_percent; 0 = off). A Slider in
##   the panel sets the HP percent; a +/- button pair (by original widget
##   name) steps it by STEP_PERCENT (TWILIGHT 근사); a Text widget without a
##   TextDesc row and named like a value shows the percent.
## - PANEL_CONSUMABLE: 스케줄 시작 전 부족한 소모품 구매 먼저 시작 (buy_first).
## - PANEL_MAINTAINSCHEDULE: 사망 시 스케줄 유지 (keep_on_death).
## - PANEL_RESTORE: 자동 복구 (restore).
## - PANEL_STORAGE / PANEL_SELL: 자동 보관 / 자동 판매 of the town steps
##   (schedule deposit / sell); unavailable (the original BTN_DISABLED label)
##   while no 통합 창고 auto-deposit / 아이템 매입 auto-sell target is set.
## - PANEL_BUY_ITEM: 자동 구매 - 잡화상 (buy). The registration list stays in
##   the TWILIGHT settings screen.
## - PANEL_BUY_MAGIC: 자동 구매 - 마법 주문서 상인 is 미해석 (the merchant is
##   not pinned): always unavailable, nothing is saved or run.
## Each panel shows BTN_ON / BTN_OFF for the saved value and BTN_DISABLED
## (the layout's own disabled state) while the option is unavailable; a
## panel without BTN_DISABLED shows BTN_OFF in its disabled display state.
const SCHEDULE=preload("res://scripts/warehouse/schedule_return.gd")
const MEMBER="UI/Schedule/Schedule_Tap_Option.csb"
const TOOLTIP="UI/Schedule/Schedule_Tooltip.csb"
## Original panel widget name (upper case) -> option.
const PANELS: Dictionary={
	"PANEL_AUTOTELEPORT":"save_life",
	"PANEL_CONSUMABLE":"buy_first",
	"PANEL_MAINTAINSCHEDULE":"keep_on_death",
	"PANEL_RESTORE":"restore",
	"PANEL_STORAGE":"deposit",
	"PANEL_SELL":"sell",
	"PANEL_BUY_MAGIC":"buy_magic",
	"PANEL_BUY_ITEM":"buy"}
## Option -> the schedule_return feature whose original rows it needs.
const FEATURES: Dictionary={"save_life":"save_life","buy_first":"buy","keep_on_death":"dead","restore":"restore","buy":"buy"}
const STATES: Dictionary={"BTN_ON":"on","BTN_OFF":"off","BTN_DISABLED":"disabled"}
## TWILIGHT 근사: the HP percent 자동 귀환 starts at when switched on without
## an authored Slider percent, and the +/- step. No original value is pinned.
const DEFAULT_PERCENT: int=50
const STEP_PERCENT: int=10
## Player-facing; the reason (the merchant is not pinned: 미해석) is above.
const UNRESOLVED_MAGIC: String="자동 구매 - 마법 주문서 상인은 사용할 수 없습니다"
const _PLUS: Array[String]=["PLUS","ADD","INC","UP","RIGHT","NEXT"]
const _MINUS: Array[String]=["MINUS","SUB","DEC","DOWN","LEFT","PREV"]
const _VALUE: Array[String]=["PERCENT","VALUE","NUM","COUNT","HP","RATE"]
const _HELP: Array[String]=["HELP","TOOLTIP","INFO"]

## --- Layout (from the original tree) -------------------------------------------

static func _widget(node: Dictionary) -> Dictionary:
	var options: Dictionary=node.get("options",{}) if node.get("options") is Dictionary else {}
	return options.get("widgetOptions",options.get("nodeOptions",options))

static func _member_of(node: Dictionary) -> String:
	var options: Dictionary=node.get("options",{}) if node.get("options") is Dictionary else {}
	var member: String=str(options.get("fileName",""))
	return member if member.is_empty() or member.begins_with("UI/") else "UI/"+member

## The TextDesc prefix of a member: its file name, upper case
## (UI/Schedule/Schedule_Tap_Option.csb -> SCHEDULE_TAP_OPTION).
static func text_prefix(member: String) -> String:
	return member.get_file().get_basename().to_upper()

## {ok, option:{name, path, member}, hunt:{name, path}} for the Schedule_All
## tree `root`: the ProjectNodes that mount the option and hunt tabs.
static func locate_tabs(root: Dictionary) -> Dictionary:
	var found: Dictionary={}
	_find_projects(root.get("children",[]),[],found)
	if not found.has("option"):return {"ok":false,"code":"source_schedule_option_tab_missing"}
	return {"ok":true,"option":found.option,"hunt":found.get("hunt",{})}

static func _find_projects(nodes: Array, names: Array, found: Dictionary) -> void:
	for node: Variant in nodes:
		if not node is Dictionary:continue
		var name: String=str(_widget(node).get("name",""))
		var path: Array=names+[name]
		if str(node.get("classname",""))=="ProjectNode":
			var member: String=_member_of(node)
			var base: String=member.get_file().get_basename().to_upper()
			var entry: Dictionary={"name":name,"path":"/".join(path),"member":member}
			if base==text_prefix(MEMBER) and not found.has("option"):found["option"]=entry
			elif base=="SCHEDULE_TAP_HUNT" and not found.has("hunt"):found["hunt"]=entry
			continue
		_find_projects(node.get("children",[]),path,found)

## The option tab's widgets from its original tree `tree` (member `member`):
## {ok, member, panels:{option:{panel, path, states:{on,off,disabled}, sliders,
## slider_percent, steps:[{path,delta}], values, texts, inert}}, texts:
## [{path,key}], helps:[path], missing:[options]}. Paths are original names
## joined with "/" below the member root; keys are TextDesc keys.
static func resolve(tree: Dictionary, member: String=MEMBER) -> Dictionary:
	var prefix: String=text_prefix(member)
	var nodes: Array=[]
	_collect(tree.get("children",[]),[],nodes)
	var panels: Dictionary={}
	var texts: Array=[]
	var helps: Array=[]
	for node: Dictionary in nodes:
		var upper: Array=node.upper
		var key: String=prefix+"\\"+"\\".join(upper)
		if node.kind in ["Text","TextBMFont"]:texts.append({"path":node.path,"key":key,"name":node.name})
		var panel_index: int=-1
		for i: int in range(upper.size()):
			if PANELS.has(upper[i]):panel_index=i
		if panel_index<0:
			if node.kind=="Button" and _named(str(upper[-1]),_HELP):helps.append(node.path)
			continue
		var option: String=PANELS[upper[panel_index]]
		if not panels.has(option):
			panels[option]={"panel":upper[panel_index],"path":"/".join((node.names as Array).slice(0,panel_index+1)),"states":{},"sliders":[],"slider_percent":-1.0,"steps":[],"values":[],"texts":[],"inert":[]}
		var entry: Dictionary=panels[option]
		if upper.size()==panel_index+1:continue
		var leaf: String=str(upper[-1])
		if node.kind=="Button" and STATES.has(leaf) and not entry.states.has(STATES[leaf]):
			entry.states[STATES[leaf]]=node.path
		elif node.kind=="Slider":
			entry.sliders.append(node.path)
			if entry.slider_percent<0.0:entry.slider_percent=float(node.options.get("percent",-1))
		elif node.kind=="Button" and _named(leaf,_HELP):helps.append(node.path)
		elif node.kind=="Button" and _named(leaf,_PLUS):entry.steps.append({"path":node.path,"delta":STEP_PERCENT})
		elif node.kind=="Button" and _named(leaf,_MINUS):entry.steps.append({"path":node.path,"delta":-STEP_PERCENT})
		elif node.kind in ["Button","CheckBox","TextField"]:entry.inert.append(node.path)
		elif node.kind in ["Text","TextBMFont"]:
			entry.texts.append({"path":node.path,"key":key})
			if _named(leaf,_VALUE):entry.values.append({"path":node.path,"key":key,"authored":str(node.options.get("text",""))})
	var missing: Array=[]
	for option: String in PANELS.values():
		if not panels.has(option):missing.append(option)
	return {"ok":not panels.is_empty(),"code":"" if not panels.is_empty() else "source_schedule_option_panels_missing","member":member,"prefix":prefix,
		"panels":panels,"texts":texts,"helps":helps,"missing":missing}

static func _named(leaf: String, words: Array[String]) -> bool:
	for word: String in words:
		if leaf.contains(word):return true
	return false

static func _collect(children: Array, names: Array, out: Array) -> void:
	for node: Variant in children:
		if not node is Dictionary:continue
		var name: String=str(_widget(node).get("name",""))
		var path: Array=names+[name]
		var upper: Array=[]
		for part: Variant in path:upper.append(str(part).to_upper())
		var options: Dictionary=node.get("options",{}) if node.get("options") is Dictionary else {}
		out.append({"name":name,"names":path,"path":"/".join(path),"upper":upper,"kind":str(node.get("classname","")),"options":options})
		if str(node.get("classname",""))=="ProjectNode":continue
		_collect(node.get("children",[]),path,out)

## Text widgets of `tree` (member `member`) whose TextDesc row exists in
## `texts` (SCHEDULE.option_texts()): path -> original text.
static func original_texts(tree: Dictionary, member: String, texts: Dictionary) -> Dictionary:
	var prefix: String=text_prefix(member)
	var nodes: Array=[]
	_collect(tree.get("children",[]),[],nodes)
	var result: Dictionary={}
	for node: Dictionary in nodes:
		if not node.kind in ["Text","TextBMFont"]:continue
		var key: String=prefix+"\\"+"\\".join(node.upper)
		if texts.has(key):result[node.path]=str(texts[key])
	return result

## The help page of SCHEDULE.OPTION_LABELS.help (PANEL_<n> -> n-1), else 0.
static func help_page() -> int:
	for part: String in str(SCHEDULE.OPTION_LABELS.help).split("\\"):
		if part.begins_with("PANEL_") and part.trim_prefix("PANEL_").is_valid_int():return maxi(0,int(part.trim_prefix("PANEL_"))-1)
	return 0

## --- State (the maintenance schedule API) -------------------------------------

## option -> {value, percent, available, reason} from `maintenance`
## (inventory_maintenance or a test host with the same schedule_* API).
static func states(maintenance: Object) -> Dictionary:
	var schedule: Dictionary=maintenance.schedule_settings()
	var definitions: Dictionary=maintenance.schedule_definitions()
	var targets: Dictionary=maintenance.schedule_stock_targets()
	var texts: Dictionary=SCHEDULE.option_texts()
	var idle: bool=str(schedule.get("phase","idle"))=="idle"
	var result: Dictionary={}
	for option: String in PANELS.values():
		var state: Dictionary={"value":false,"available":true,"reason":"","locked":not idle}
		match option:
			"save_life":
				state.percent=int(schedule.get("save_life_percent",0))
				state.value=state.percent>0
			"deposit","sell":state.value=bool(schedule.get(option,false))
			"buy_magic":pass
			_:state.value=bool(schedule.get(option,false))
		if option=="buy_magic":
			state.available=false
			state.reason=UNRESOLVED_MAGIC
		elif option in ["deposit","sell"]:
			if int(targets.get(option,0))<=0:
				state.available=false
				var disabled: String=disabled_text(texts,"PANEL_STORAGE" if option=="deposit" else "PANEL_SELL")
				state.reason=disabled if not disabled.is_empty() else ("통합 창고 자동 보관 대상이 없습니다" if option=="deposit" else "아이템 매입 자동 판매 대상이 없습니다")
		elif not SCHEDULE.feature(definitions,str(FEATURES[option])):
			state.available=false
			state.reason=str(definitions.get("reason","")) if not definitions.get("ok",false) else "원본 스케줄 보고 유형이 없어 사용할 수 없습니다"
		elif option=="save_life" and str(maintenance.schedule_scroll_key(int(definitions.get("scroll_id",0)))).is_empty():
			state.available=false
			var label: String=SCHEDULE.option_label("save_life_disabled",texts)
			state.reason=label if not label.is_empty() else "귀환 주문서가 없어 자동 귀환을 사용할 수 없습니다"
		result[option]=state
	return result

## The original disabled label of `panel` (its BTN_DISABLED text row), or "".
static func disabled_text(texts: Dictionary, panel: String) -> String:
	var keys: Array=texts.keys()
	keys.sort()
	for key: Variant in keys:
		if str(key).begins_with(text_prefix(MEMBER)+"\\") and str(key).contains("\\"+panel+"\\BTN_DISABLED\\"):return str(texts[key])
	return ""

## Switches `option` through the maintenance API: {ok, reason}. 자동 귀환
## switches between off (0) and `start_percent` (the authored Slider percent,
## else DEFAULT_PERCENT).
static func toggle(maintenance: Object, option: String, start_percent: int=DEFAULT_PERCENT) -> Dictionary:
	var state: Dictionary=states(maintenance).get(option,{})
	if state.is_empty():return {"ok":false,"reason":"알 수 없는 스케줄 옵션"}
	if not state.available:return {"ok":false,"reason":str(state.reason)}
	match option:
		"save_life":return maintenance.schedule_set_options({"save_life_percent":0 if state.value else clampi(start_percent,1,100)})
		"deposit","sell":
			var schedule: Dictionary=maintenance.schedule_settings()
			var stock: Dictionary={"deposit":bool(schedule.get("deposit",false)),"sell":bool(schedule.get("sell",false))}
			stock[option]=not state.value
			return maintenance.schedule_set_stock(stock.deposit,stock.sell)
	return maintenance.schedule_set_options({option:not state.value})

## Sets the 자동 귀환 HP percent (0 = off) through the maintenance API.
static func set_percent(maintenance: Object, percent: int) -> Dictionary:
	var state: Dictionary=states(maintenance).get("save_life",{})
	if not state.get("available",false):return {"ok":false,"reason":str(state.get("reason",""))}
	return maintenance.schedule_set_options({"save_life_percent":clampi(percent,0,100)})

static func step_percent(maintenance: Object, delta: int) -> Dictionary:
	return set_percent(maintenance,clampi(int(maintenance.schedule_settings().get("save_life_percent",0))+delta,0,100))

## --- Spec (window bindings) ---------------------------------------------------

## The shown state of a panel: on / off / disabled.
static func shown(state: Dictionary) -> String:
	if not state.get("available",false):return "disabled"
	return "on" if state.get("value",false) else "off"

## Text with the HP percent in an original placeholder ({0}, %d, %s).
static func with_percent(text: String, percent: int) -> String:
	return text.replace("{0}",str(percent)).replace("%d",str(percent)).replace("%s",str(percent))

## A value widget's text: the percent in the authored format ("30%" keeps
## its sign; a bare number stays bare).
static func value_text(authored: String, percent: int) -> String:
	return "%d%%" % percent if authored.strip_edges().ends_with("%") else str(percent)

## Spec entries (window kit) under `base` (the option project's node name +
## "/") for `layout` (resolve()) and `state` (states()). `actions` receives
## _option_toggle(option), _option_refused(option), _option_percent(percent)
## (Slider), _option_step(delta) and _option_help().
static func spec(layout: Dictionary, state: Dictionary, base: String, actions: Object, texts: Dictionary) -> Dictionary:
	var result: Dictionary={}
	# Every Text widget with a TextDesc row shows the original text.
	for text: Dictionary in layout.get("texts",[]):
		if texts.has(text.key):result[base+str(text.path)]={"role":"source_text","text":str(texts[text.key])}
	for option: String in layout.get("panels",{}):
		var entry: Dictionary=layout.panels[option]
		var current: Dictionary=state.get(option,{"available":false,"value":false})
		var display: String=shown(current)
		var toggle: Callable=Callable(actions,"_option_toggle").bind(option)
		var refused: Callable=Callable(actions,"_option_refused").bind(option)
		var has_disabled: bool=entry.states.has("disabled")
		for name: String in entry.states:
			var visible: bool=name==display or (display=="disabled" and not has_disabled and name=="off")
			var rule: Dictionary={"visible":visible,"activate":refused if display=="disabled" else toggle}
			if display=="disabled" and not has_disabled and name=="off":rule["displaystate"]=false
			result[base+str(entry.states[name])]=rule
		var percent: int=int(current.get("percent",0))
		if option=="save_life":
			for text: Dictionary in entry.texts:
				var rule: Variant=result.get(base+str(text.path))
				if rule is Dictionary and str(rule.text)!=with_percent(str(rule.text),percent):rule.text=with_percent(str(rule.text),percent)
			for value: Dictionary in entry.values:
				if not texts.has(value.key):result[base+str(value.path)]={"role":"source_text","text":value_text(str(value.authored),percent)}
			for path: String in entry.sliders:
				var rule: Dictionary={"percent":float(percent),"activate":Callable(actions,"_option_percent") if current.get("available",false) else Callable(actions,"_option_slider_refused")}
				if not current.get("available",false):rule["displaystate"]=false
				result[base+path]=rule
			for step: Dictionary in entry.steps:
				result[base+str(step.path)]={"activate":Callable(actions,"_option_step").bind(int(step.delta)) if current.get("available",false) else refused}
	for path: String in layout.get("helps",[]):result[base+path]={"activate":Callable(actions,"_option_help")}
	return result

## One SCHEDULE_OPTION_TAB record per panel: the option, its widgets'
## original paths, the shown state and every resolved original text.
static func describe(layout: Dictionary, state: Dictionary, texts: Dictionary) -> Array:
	var lines: Array=[]
	for option: String in PANELS.values():
		var entry: Dictionary=layout.get("panels",{}).get(option,{})
		var current: Dictionary=state.get(option,{})
		var resolved: Dictionary={}
		for text: Dictionary in entry.get("texts",[]):resolved[str(text.path)]=str(texts.get(text.key,""))
		lines.append({"option":option,"panel":str(entry.get("panel","")),"found":not entry.is_empty(),"path":str(entry.get("path","")),
			"state":shown(current) if not current.is_empty() else "",
			"value":current.get("value",false),"percent":current.get("percent",-1),"available":current.get("available",false),"reason":str(current.get("reason","")),
			"locked":current.get("locked",false),"widgets":entry.get("states",{}),"sliders":entry.get("sliders",[]),"steps":entry.get("steps",[]),
			"values":entry.get("values",[]),"inert":entry.get("inert",[]),"texts":resolved})
	return lines
