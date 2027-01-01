extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 설정 window: Option_All (full frame, title, close, the six
## tabs 기본 / 조작 / 환경 / 출력 / 알림 / 정보) with every authored row of
## every tab page connected. The rows are read from the pages' own original
## trees (no row list is redrawn): an On / Off pair (Btn_<X>_On / _Off), a
## Btn_CheckBox toggle (Btn_Normal / Btn_Disabled), a Btn_CheckBox choice
## (the selected choice shown; its Btn_Popup_Set_* popup picks another), a
## checkbox group (Nd_Checkbox_Group / Nd_Rank), an original slider
## (Option_Slider_A / _B, drawn from its own bar / progress / ball pictures by
## source_option_slider) or a single action button.
## Rows with a TWILIGHT owner change that owner:
## - 환경 배경음 = the master volume (renewal_settings audio/volume); 효과음
##   scales the effect voices; 게임 프레임 조절 = the frame cap (낮음 30, 보통
##   60, 높음 no cap); 화면 비율 = the window aspect (기본 keep / 꽉찬 expand);
##   UI 크기 is the original's blocked row (Btn_Block: 100% on this device).
## - 조작 (Option_Tab_Hunt, its left menu 자동 탐색 / 자동 사냥 제어 / 자동 획득 /
##   거래 of Trade_List_Button rows): 탐색 범위 = the auto-hunt search radius;
##   자동 획득 = what AUTO and the 줍기 button collect (loot_pickup_rules);
##   물약 자동 사용 = the HP 회복제 auto-use switch and its slider the HP ratio
##   (World consumable_auto); 자동 절전모드 = the 절전 모드 screen after
##   that time without a touch (power_saving_mode.gd); 버추얼 패드 사용 = the stick; 퀵 슬롯 초기화 / 개별 초기화 /
##   커스텀 슬롯 초기화 = clearing the slots / their auto-use / the slot pages
##   (World quickslot edits, a second tap confirms).
## - 출력: 오브젝트 간소화 (이펙트 간소화 + 동시 이펙트 수 줄이기), 렌더링 품질
##   낮음 (이펙트 간소화), 이펙트 프레임 드랍 최적화 (동시 이펙트 수 줄이기),
##   섬광 이펙트 감소 (움직임 줄이기), 대미지 / 회피 이펙트 출력 (combat numbers),
##   NPC 이름 출력 (the town NPC and map marker names: World set_npc_names_visible),
##   드롭 아이템 이름 출력 (floor item names: World set_drop_item_names_visible),
##   플레이어 캐릭터 이름 출력 (the player's and AI users' names: World
##   set_character_names_visible).
## - 알림: 체력 / 무게 / 피격 알림 (their slider thresholds, 진동, 알림음) warn
##   on the HUD (source_option_warnings).
## - 정보: 캐릭터 이름, 버전, 쿠폰, 캐릭터 선택 / 로그아웃 (lobby), 계정 탈퇴's
##   place = TWILIGHT 세부 설정, 만든 사람들 answers with a notice.
## Every other row (party / trade / push / signal settings of the online
## client) is stored in source_option_prefs and shown as chosen.
const ROOT="UI/Option/Option_All.csb"
const PackVersion=preload("res://scripts/ui/original_ui/source_ui_pack_version.gd")
const Prefs=preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const SAVE_WRITER = preload("res://scripts/skills/save_file_writer.gd")
const OptionSlider=preload("res://scripts/ui/original_ui/source_option_slider.gd")
const SETTINGS_PATH=preload("res://scripts/ui/saved_ui_settings.gd").SETTINGS_PATH
const MENU_ROW="UI/Trade/Trade_List_Button.csb"
## tab -> [pressed button, released button, page project]
const TABS={"game":["Btn_Hunt_On","Btn_Hunt_Off","Option_Tab_Game"],"control":["Btn_Looting_On","Btn_Looting_Off","Option_Tab_Hunt"],
	"sound":["Btn_Sound_On","Btn_Sound_Off","Option_Tab_Sound"],"output":["Btn_Etc_On","Btn_Etc_Off","Option_Tab_Etc"],
	"notice":["Btn_Notice_On","Btn_Notice_Off","Option_Tab_Notice"],"info":["Btn_Info_On","Btn_Info_Off","Option_Tab_Info"]}
const CONNECTED: Array[String]=["game","control","sound","output","notice","info"]
const POTION_STEP: int=10
const POLICY=preload("res://scripts/consumable_auto_policy.gd")
const PAGES: Array[String]=["Option_Tab_Hunt","Option_Tab_Looting","Option_Tab_Sound","Option_Tab_Game","Option_Tab_Etc","Option_Tab_Notice","Option_Tab_Info","Option_Popup_Help","Option_Popup_Help_AutoGet","Option_Popup_Help_Potion"]
const HELP_POPUPS: Array[String]=["Option_Popup_Help","Option_Popup_Help_AutoGet","Option_Popup_Help_Potion"]
## Option_Tab_Hunt's left menu: [page id, label, the page's ListView].
const HUNT_PAGES: Array=[["search","자동 탐색","ListView_Search"],["control","자동 사냥 제어","ListView_AutoControl"],["get","자동 획득","ListView_AutoGet"],["exchange","거래","ListView_Exchange"]]
## Authored rows whose every control is authored hidden (older or siege-only
## rows): left out of the lists so they leave no gap.
const HIDDEN_ROWS: Array[String]=["control/ListView_AutoControl/Panel_13","control/ListView_AutoControl/Panel_3","output/ListView_1/Panel_BossAlarm","output/ListView_1/Panel_Low","output/ListView_2/Panel_Simplify"]
## Page nodes outside the rows: the 링크 page (account link of the online
## client), the sound picker list and the recharge bar.
const HIDDEN_NODES: Dictionary={"control":["ListView_Link","Nd_Popup_Link","Bar_Recharge"],"notice":["Nd_SoundSet"],"info":["LeftContents/Login_Account"]}
## Rows of two pages that are one setting.
const ALIASES: Dictionary={
	"control/ListView_AutoControl/Panel_2":"game/ListView/Panel_Selecter",
	"control/ListView_AutoControl/Panel_5":"game/ListView/Panel_Pad",
	"control/ListView_AutoControl/Panel_7":"game/ListView/Panel_Priority",
	"control/ListView_AutoControl/Panel_11":"game/ListView/Panel_Maintain",
	"control/ListView_AutoControl/Panel_9":"game/ListView/Panel_Invite",
}
## Original choice names stored as one value ("on" / "off" for the switches).
const VALUE_NAMES: Dictionary={"Active":"on","Inactive":"off","Refusal":"Reject"}
## A choice row and the popup that picks its value.
const POPUPS: Dictionary={
	"game/ListView/Panel_Invite":"Btn_Popup_Set_Invite","game/ListView/Panel_Request":"Btn_Popup_Set_Request",
	"sound/Content_1/FPS":"Btn_Popup_Set_Quality","output/ListView_2/Panel_Quality":"Btn_Popup_Set_Quality",
	"output/ListView_2/Panel_Invoke":"Btn_Popup_Set_Output","notice/ListView/Panel_Acquisition":"Btn_Popup_Acquisition",
}
## Help buttons and the help popup they show.
const HELP_BUTTONS: Dictionary={
	"control/ListView_AutoControl/Panel_1/Btn_Help":"Option_Popup_Help_Potion",
	"control/ListView_AutoControl/Panel_7/Btn_HelpBox":"Option_Popup_Help",
	"control/ListView_AutoGet/Panel_5/Btn_Help":"Option_Popup_Help_AutoGet",
	"control/ListView_AutoGet/Panel_6/Btn_Help":"Option_Popup_Help_AutoGet",
}
const MASTER_VOLUME_KEY="sound/Content_0/BackgroundSound"
const POTION_KEY="control/ListView_AutoControl/Panel_1"
const SIMPLE_KEY="output/ListView_1/Panel_SimpleNPC"
const NPC_NAMES_KEY="output/ListView_1/Panel_Npc"
const QUALITY_KEY="output/ListView_2/Panel_Quality"
const FRAME_SKIP_KEY="output/ListView_2/Panel_FrameSkip"
const FLASH_KEY="output/ListView_2/Panel_Flash"
## 퀵슬롯 귀환 주문서 자동 변경: owned by World (saved per character).
const RETURN_KEY="control/ListView_AutoControl/Panel_ItemAutoChange"
## Rows whose sound or effect this game does not have (no original sound file is
## installed; the effects were never made): what is really there is shown, and
## a tap says so instead of storing a value nothing reads.
const UNSUPPORTED: Dictionary={
	"sound/Content_0/AmbientSound":"off","sound/Content_1/WarningSound":"off",
	"notice/Nd_Potion/Btn_Sound":"off","notice/Nd_Hp/Btn_Sound":"off","notice/Nd_Weight/Btn_Sound":"off","notice/Nd_Attack/Btn_Sound":"off",
	"output/ListView_1/Panel_CharacterInfo":"on","output/ListView_1/Panel_MyCharacter":"off","output/ListView_1/Panel_NpcWordBalloon":"off","output/ListView_1/Panel_Dialogue":"off",
	"output/ListView_2/Panel_Exp":"off","output/ListView_2/Panel_Adena":"off","output/ListView_2/Panel_Kill":"off","output/ListView_2/Panel_Einhasad":"off",
	# No other player invites, asks to join, trades or shares a party here
	# (control Panel_9 is an ALIAS of the first party row; the second one's place
	# holds this game's 오프라인 보상, _offline_row). The rows
	# without an Off choice keep the authored one.
	"game/ListView/Panel_Invite":"Reject","game/ListView/Panel_Request":"Reject",
	"control/ListView_Exchange/Panel_1":"off","control/ListView_Exchange/Panel_2":"All",
	"notice/ListView/Panel_Acquisition":"All",
}
const UNSUPPORTED_TEXT="이 항목은 지원하지 않습니다"
const QUEST_RANK_KEY="game/Nd_Select/Nd_Rank/5"
const UI_SCALE_KEY="sound/Content_1/UIScale"
const RESET_ACTIONS: Dictionary={
	"game/ListView/Panel_Reset/Btn_Move":"clear","control/ListView_AutoControl/Panel_8/Btn_Reset":"clear",
	"control/ListView_AutoControl/Panel_8_1/Btn_Reset":"auto_off","control/ListView_AutoControl/Panel_CustomSlot/Btn_Reset":"pages",
}
const PAD_MOVE_ACTIONS: Array[String]=["game/ListView/Panel_Move/Btn_Move","control/ListView_AutoControl/Panel_6/Btn_Move"]
const CONFIRM_MSEC: int=3000
var tab: String="sound"
var hunt_page: String="control"
var _popup: String=""
var _help: String=""
var _coupon_editor: LineEdit
var _coupon_field: Node2D
var _pending_reset: String=""
var _pending_reset_at: int=0
## tab -> scanned controls (per pack).
var _controls: Dictionary={}
var _controls_pack: int=0
var _sliders: Dictionary={}

func _root_member() -> String:
	return ROOT

func open(parent: Node, first_tab: String="sound") -> Dictionary:
	tab=first_tab if TABS.has(first_tab) and first_tab in CONNECTED else "sound"
	_popup=""
	_help=""
	return open_window(parent)

## Opening, switching tabs, and refreshing all stage their textures here.
func _stage() -> Dictionary:
	var scoped: bool = _pack != null and _pack.has_method("set_settings_frame_scope")
	var previous: bool = _pack.set_settings_frame_scope(true) if scoped else false
	var result := super._stage()
	if scoped:
		_pack.set_settings_frame_scope(previous)
	if not result.get("ok", false):
		return result
	# The old field is only queued for deletion. Give back its borrowed
	# editor before mounting the replacement in the live scene.
	if is_instance_valid(_coupon_field):
		_coupon_field.release_editor()
	_coupon_field = null
	if tab != "info":
		return result
	var located := _locate(_scene, _out, "Coupon/TextField")
	var node: Node = located.player.source_nodes.get(located.offset) if located.get("ok", false) else null
	var field: Node2D = node.get_meta("source_text_field") if is_instance_valid(node) and node.has_meta("source_text_field") else null
	if is_instance_valid(field):
		var attached: Dictionary = field.attach_editor(false)
		if attached.get("ok", false):
			_coupon_field = field
			field.unsupported_input.connect(_restore_coupon_editor.bind(field), CONNECT_DEFERRED)
			return result
	close()
	last_result = _fail("source_option_coupon_input_unavailable")
	return last_result

func coupon_editor() -> Control:
	return _coupon_field.input_control() if is_instance_valid(_coupon_field) else null

func close() -> void:
	_pending_reset=""
	if is_instance_valid(_coupon_field):
		_coupon_field.release_editor()
	_coupon_field = null
	if is_instance_valid(_coupon_editor):
		_coupon_editor.queue_free()
	_coupon_editor = null
	_sliders.clear()
	super.close()

## The saved master volume, 0..100.
static func volume() -> float:
	var saved:=ConfigFile.new()
	saved.load(SETTINGS_PATH)
	return clampf(float(saved.get_value("audio","volume",100.0)),0.0,100.0)

static func volume_step(value: float) -> int:
	return clampi(roundi(value/10.0),0,10)

## --- The pages' controls ------------------------------------------------------

## The controls of `name`'s page, read once per pack from its original tree:
## [{kind, key, path, choices, default, ...}] (path: the node path under the
## page project; key: "<tab>/<row path>").
func controls(name: String) -> Array:
	var id: int=_pack.get_instance_id() if _pack!=null else 0
	if id!=_controls_pack:
		_controls={}
		_controls_pack=id
	if not _controls.has(name):
		var found: Array=[]
		var tree: Dictionary=_read_stage_tree("UI/Option/"+str(TABS[name][2])+".csb") if _pack!=null else {}
		for child: Dictionary in tree.get("children",[]):_scan(child,"",name,found)
		_controls[name]=found
	return _controls[name]

static func _widget(node: Dictionary) -> Dictionary:
	var options: Dictionary=node.get("options",{})
	return options.get("widgetOptions",options.get("nodeOptions",options))

static func _value_name(choice: String) -> String:
	return str(VALUE_NAMES.get(choice,choice))

func _scan(node: Dictionary, parent: String, name: String, found: Array) -> void:
	var widget: Dictionary=_widget(node)
	var own: String=str(widget.get("name",""))
	var path: String=own if parent.is_empty() else parent+"/"+own
	var key: String=name+"/"+path
	if key in HIDDEN_ROWS or path in HIDDEN_NODES.get(name,[]):return
	var kind: String=str(node.get("classname",""))
	if kind in ["Button","Text","ImageView","Sprite","Particle","TextField"]:return
	if kind=="ProjectNode":
		var file: String=str(node.get("options",{}).get("fileName",""))
		if file.contains("Option_Slider"):found.append({"kind":"slider","key":name+"/"+parent,"path":path,"member":"UI/"+file if not file.begins_with("UI/") else file})
		return
	var buttons: Array=[]
	for child: Dictionary in node.get("children",[]):
		if str(child.get("classname",""))=="Button":buttons.append([str(_widget(child).get("name","")),int(_widget(child).get("visible",1))!=0])
	if not buttons.is_empty():_classify(buttons,own,parent,path,name,found)
	for child: Dictionary in node.get("children",[]):_scan(child,path,name,found)

func _classify(buttons: Array, own: String, parent: String, path: String, name: String, found: Array) -> void:
	var names: Array[String]=[]
	for button: Array in buttons:names.append(str(button[0]))
	if own=="Btn_CheckBox":
		var row_key: String=name+"/"+parent
		if names.size()==2 and names.has("Btn_Normal") and names.has("Btn_Disabled"):
			found.append({"kind":"toggle","key":row_key,"path":path,"default":"on" if bool(buttons[names.find("Btn_Normal")][1]) else "off"})
			return
		var choices: Array[String]=[]
		var fallback: String=""
		for button: Array in buttons:
			var choice: String=str(button[0]).trim_prefix("Btn_")
			choices.append(choice)
			if fallback.is_empty() and bool(button[1]):fallback=_value_name(choice)
		found.append({"kind":"choice","key":row_key,"path":path,"choices":choices,"default":fallback if not fallback.is_empty() else _value_name(choices[0])})
		return
	# On / Off pairs: Btn_<X>_On + Btn_<X>_Off.
	var bases: Array[String]=[]
	var selected: String=""
	for button: Array in buttons:
		var button_name: String=str(button[0])
		for suffix: String in ["_On","_Off"]:
			if not button_name.ends_with(suffix):continue
			var base: String=button_name.trim_suffix(suffix)
			var other: String=base+("_Off" if suffix=="_On" else "_On")
			if not names.has(other):continue
			if not bases.has(base):bases.append(base)
			if suffix=="_On" and bool(button[1]) and selected.is_empty():selected=base
	var single: Array=[]
	for button: Array in buttons:
		var button_name: String=str(button[0])
		var paired: bool=false
		for base: String in bases:
			if button_name==base+"_On" or button_name==base+"_Off":paired=true
		if not paired:single.append(button_name)
	if not bases.is_empty():
		var choices: Array[String]=[]
		for base: String in bases:choices.append(base.trim_prefix("Btn_"))
		if own.begins_with("Btn_Popup"):
			found.append({"kind":"popup","key":name+"/"+path,"popup":own,"path":path,"choices":choices})
		elif own in ["Nd_Checkbox_Group","Nd_Rank"]:
			for base: String in bases:
				var item: String=base.trim_prefix("Btn_")
				var on: bool=false
				for button: Array in buttons:
					if str(button[0])==base+"_On":on=bool(button[1])
				found.append({"kind":"item","key":name+"/"+path+"/"+item,"path":path,"base":base,"default":"on" if on else "off"})
		else:
			found.append({"kind":"pair","key":name+"/"+path,"path":path,"choices":choices,"default":_value_name(selected.trim_prefix("Btn_")) if not selected.is_empty() else _value_name(choices[0])})
	for button_name: String in single:
		if own.begins_with("Btn_Popup"):continue
		found.append({"kind":"action","key":name+"/"+path+"/"+button_name,"path":path,"button":button_name})

func _canonical(key: String) -> String:
	return str(ALIASES.get(key,key))

## The current value of a row (its TWILIGHT owner's when it has one).
func row_value(key: String, fallback: Variant="") -> String:
	var canonical: String=_canonical(key)
	if UNSUPPORTED.has(canonical):return UNSUPPORTED[canonical]
	match canonical:
		POTION_KEY:return "on" if bool(potion_settings().hp_enabled) else "off"
		SIMPLE_KEY:return "on" if simple_objects() else "off"
		NPC_NAMES_KEY:return "on" if npc_names() else "off"
		QUALITY_KEY:
			if _visual("effect_detail","full")=="low":return "Low"
			var stored: String=str(Prefs.value(canonical,"High"))
			return "High" if stored=="Low" else stored
		FRAME_SKIP_KEY:return "on" if bool(_visual("limit_effect_count",false)) else "off"
		FLASH_KEY:return "on" if bool(_visual("reduced_motion",false)) else "off"
		UI_SCALE_KEY:return "100%"
		RETURN_KEY:return "on" if _regional_return() else "off"
		# No quest of this game stays in progress with monsters to kill.
		Prefs.QUEST_FIRST_KEY,QUEST_RANK_KEY:return "off"
		# Nothing chosen yet: show what the game does, not the authored mark.
		Prefs.FPS_KEY:fallback="Normal"
		Prefs.PAD_KEY,Prefs.SLOT_ORDER_KEY:fallback="on"
		_:
			# One setting on two pages reads the same on both.
			if canonical!=key:fallback=_control(canonical).get("default",fallback)
			fallback=Prefs.UNTOUCHED.get(canonical,fallback)
	return str(Prefs.value(canonical,fallback))

func _control(key: String) -> Dictionary:
	for name: String in TABS:
		if name=="info":continue
		for found: Dictionary in controls(name):
			if found.key==key:return found
	return {}

## 버전 정보. Developer builds: the project version (or the game name), the
## UI pack with its SHA and the icon pack status. Release builds (2026-12-10
## release scan): the version, the UI pack name (and the reinstall notice
## when it is old or missing), and the icon line only when icons are missing.
static func version_text(version: String, pack_info: Dictionary, icons: Dictionary, developer: bool = preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	var ICONS := preload("res://scripts/ui/item_icon_resource_status.gd")
	if developer:
		# Two lines fit the authored 500x45 Text_Desc; the icon line only when
		# icons are missing (then the row is a notice, as in release).
		return (version if not version.is_empty() else "TWILIGHT")+"\n"+PackVersion.label(pack_info)+("" if bool(icons.get("ok", false)) else "\n"+ICONS.label(icons))
	var lines: Array[String] = []
	if not version.is_empty(): lines.append("버전 " + version)
	if not bool(pack_info.get("installed", false)): lines.append("UI 팩 설치 안 됨")
	else: lines.append("UI 팩 %s%s" % [str(pack_info.get("name", "")), " · 오래됨" if bool(pack_info.get("outdated", false)) else ""])
	if not bool(icons.get("ok", false)): lines.append(ICONS.label(icons))
	return "\n".join(lines)

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Fx_Img_BG_Particle"]={"exclude":true}
	for name: String in TABS:
		var on: bool=name==tab
		spec["Nd_TabMenu/"+str(TABS[name][0])]={"visible":on,"activate":Callable(self,"_tab_requested").bind(name)}
		spec["Nd_TabMenu/"+str(TABS[name][1])]={"visible":not on,"activate":Callable(self,"_tab_requested").bind(name)}
	var page: String=str(TABS[tab][2])
	for other: String in PAGES:
		if other!=page and other not in HELP_POPUPS:spec[other]={"exclude":true}
	spec[page]={"visible":true}
	for help: String in HELP_POPUPS:
		spec[help]={"visible":help==_help}
		spec[help+"/Btn_Close"]={"activate":Callable(self,"_help_closed")}
		for confirm: String in ["Nd_Popup/Btn_Confirm","Nd_Popup_Help_Auto/Btn_Confirm","Nd_Popup_Help_Potion/Btn_Confirm"]:spec[help+"/"+confirm]={"activate":Callable(self,"_help_closed")}
	if tab=="info":
		_info_spec(spec)
		return spec
	var p: String=page+"/"
	for hidden: String in HIDDEN_NODES.get(tab,[]):spec[p+hidden]={"exclude":true}
	for row: String in HIDDEN_ROWS:
		if row.begins_with(tab+"/"):spec[p+row.trim_prefix(tab+"/")]={"exclude":true}
	for found: Dictionary in controls(tab):_control_spec(spec,p,found)
	match tab:
		"control":_hunt_spec(spec,p)
		"sound":_sound_spec(spec,p)
		"output":_row_lists(spec,p,["ListView_1","ListView_2"])
		"game":_row_lists(spec,p,["ListView"])
		"notice":
			_row_lists(spec,p,["ListView"])
			_notice_spec(spec,p)
	return spec

## The pages' authored rows are touch panels over their ListView: a drag that
## starts on a row's text or empty part moves the list, as on its buttons.
func _walk(node: Dictionary, member: String, parent_key: String, chain: Array, rules: Dictionary, scope: Array[int], bindings: Dictionary, external: Array, out: Dictionary, list_key: String) -> void:
	if list_key.is_empty() and node.get("classname")=="ListView":list_key=parent_key+"/"+str(_widget(node).get("name",""))
	super._walk(node,member,parent_key,chain,rules,scope,bindings,external,out,list_key)

func _control_spec(spec: Dictionary, p: String, found: Dictionary) -> void:
	var at: String=p+str(found.path)+"/"
	match str(found.kind):
		"toggle":
			var on: bool=row_value(found.key,found.default)=="on"
			spec[at+"Btn_Normal"]={"visible":on,"activate":Callable(self,"choose").bind(found.key,"off")}
			spec[at+"Btn_Disabled"]={"visible":not on,"activate":Callable(self,"choose").bind(found.key,"on")}
		"pair":
			var selected: String=row_value(found.key,found.default)
			for choice: String in found.choices:
				var value: String=_value_name(choice)
				spec[at+"Btn_"+choice+"_On"]={"visible":selected==value,"activate":Callable(self,"choose").bind(found.key,value)}
				spec[at+"Btn_"+choice+"_Off"]={"visible":selected!=value,"activate":Callable(self,"choose").bind(found.key,value)}
		"item":
			var on: bool=row_value(found.key,found.default)=="on"
			spec[at+str(found.base)+"_On"]={"visible":on,"activate":Callable(self,"choose").bind(found.key,"off")}
			spec[at+str(found.base)+"_Off"]={"visible":not on,"activate":Callable(self,"choose").bind(found.key,"on")}
		"choice":
			var selected: String=row_value(found.key,found.default)
			for choice: String in found.choices:
				spec[at+"Btn_"+choice]={"visible":selected==_value_name(choice),"activate":Callable(self,"_choice_pressed").bind(found.key)}
		"popup":
			var owner: String=_popup_owner(found.key)
			var selected: String=row_value(owner,_control(owner).get("default","")) if not owner.is_empty() else ""
			spec[p+str(found.path)]={"visible":not owner.is_empty() and _popup==owner}
			for choice: String in found.choices:
				var value: String=_value_name(choice)
				spec[at+"Btn_"+choice+"_On"]={"visible":selected==value,"activate":Callable(self,"_popup_choose").bind(owner,value)}
				spec[at+"Btn_"+choice+"_Off"]={"visible":selected!=value,"activate":Callable(self,"_popup_choose").bind(owner,value)}
		"slider":
			# The renderer mounts no Slider widget: source_option_slider
			# draws it at the project's place (_mount_slider).
			spec[p+str(found.path)]={"exclude":true}
		"action":
			spec[at+str(found.button)]={"activate":Callable(self,"action").bind(found.key)}
			# The pack's quick-slot reset row reuses the pad row's "위치 이동"
			# button; the control tab's same reset is titled "초기화".
			if str(found.key)=="game/ListView/Panel_Reset/Btn_Move":spec[at+str(found.button)]["title"]="초기화"

## The choice row a popup control (by its key) belongs to ("" when none).
func _popup_owner(popup_key: String) -> String:
	var name: String=popup_key.get_slice("/",0)
	var popup: String=popup_key.get_slice("/",popup_key.get_slice_count("/")-1)
	for owner: String in POPUPS:
		if owner.begins_with(name+"/") and POPUPS[owner]==popup:return owner
	return ""

## Every authored row of each list (minus HIDDEN_ROWS) is shown.
func _row_lists(spec: Dictionary, p: String, lists: Array) -> void:
	var tree: Dictionary=_read_stage_tree("UI/Option/"+str(TABS[tab][2])+".csb")
	for list: String in lists:
		var rows: Array=[]
		for node: Dictionary in tree.get("children",[]):
			if str(_widget(node).get("name",""))!=list:continue
			for row: Dictionary in node.get("children",[]):
				if tab+"/"+list+"/"+str(_widget(row).get("name","")) in HIDDEN_ROWS:continue
				rows.append(int(row.get("_offset",-1)))
		var entry: Dictionary=spec.get(p+list,{})
		entry["row_offsets"]=rows
		spec[p+list]=entry

func _hunt_spec(spec: Dictionary, p: String) -> void:
	for entry: Array in HUNT_PAGES:
		var shown: bool=entry[0]==hunt_page
		spec[p+str(entry[2])]={"visible":shown} if shown else {"exclude":true}
	_row_lists(spec,p,[_hunt_list()])
	spec[p+"Sp_Texture"]={"exclude":true}
	# 물약 자동 사용's potion slots (Slot_Skill_Option) are the existing
	# auto-use order (HP 회복제 first); the row shows its slider and ratio.
	var row: String=p+"ListView_AutoControl/Panel_1/"
	for slot: String in ["Option_Slot","Option_Slot_2","Option_Slot_3","Option_Slot_4","Label_Notice"]:spec[row+slot]={"exclude":true}
	var potion: Dictionary=potion_settings()
	spec[row+"Text_Volume"]={"role":"source_text","text":"%d%%" % int(potion.hp_percent)}
	spec[row+"Img_Disabled"]={"visible":not bool(potion.hp_enabled)}
	var player: Dictionary=_player_values()
	for entry: Array in [["Panel_Hp_Minimum","hp","max_hp"],["Panel_Mp","mp","max_mp"]]:
		var key: String="control/ListView_AutoControl/"+str(entry[0])
		var at: String=p+"ListView_AutoControl/"+str(entry[0])+"/"
		var percent: int=Prefs.slider_amount(key)
		var maximum: int=int(player.get(entry[2],0))
		spec[at+"Text_Volume"]={"role":"source_text","text":"%d%%" % percent}
		spec[at+"Label_Amount"]={"role":"source_text","text":"%d/%d" % [ceili(float(maximum)*float(percent)/100.0),maximum]}
		spec[at+"Img_Disabled"]={"visible":row_value(key,_control(key).get("default","on"))=="off"}
	_offline_row(spec,p+"ListView_AutoControl/Panel_10/")
	for other: String in ["Panel_PotionPvp","Panel_Mp_Skill","Panel_ItemAutoChange"]:spec[p+"ListView_AutoControl/"+other+"/Img_Disabled"]={"visible":false}

## 오프라인 보상 (scripts/offline): On / Off on the 친 구 / 거 부 buttons of the
## second party row, and 받기 on its first while a reward waits.
func _offline_row(spec: Dictionary, at: String) -> void:
	var on: bool=Prefs.enabled(Prefs.OFFLINE_REWARD_KEY,true)
	var owner: Object=world()
	var waiting: bool=owner!=null and owner.get("offline_reward")!=null and not owner.offline_reward.pending.is_empty()
	spec[at+"Label"]={"role":"source_text","text":"오프라인 보상" if not waiting else "오프라인 보상 · 받을 보상 있음"}
	spec[at+"Img_Disabled"]={"visible":false}
	spec[at+"Btn_All_On"]={"visible":waiting,"title":"받기","activate":Callable(self,"_offline_reward_requested")}
	spec[at+"Btn_All_Off"]={"visible":false}
	for entry: Array in [["Btn_Friend","On","on",on],["Btn_Refusal","Off","off",not on]]:
		for state: String in ["_On","_Off"]:
			spec[at+str(entry[0])+state]={"visible":bool(entry[3])==(state=="_On"),"title":str(entry[1]),"activate":Callable(self,"choose").bind(Prefs.OFFLINE_REWARD_KEY,str(entry[2]))}

func _offline_reward_requested() -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return {"ok":world().offline_reward.open_window()}

func _hunt_list() -> String:
	for entry: Array in HUNT_PAGES:
		if entry[0]==hunt_page:return str(entry[2])
	return "ListView_AutoControl"

func _sound_spec(spec: Dictionary, p: String) -> void:
	spec[p+"Content_0/BackgroundSound/Text_Volume"]={"role":"source_text","text":str(volume_step(volume()))}
	for row: String in ["Content_0/AmbientSound","Content_0/EffectSound","Content_1/WarningSound"]:
		spec[p+row+"/Text_Volume"]={"role":"source_text","text":str(volume_step(float(slider_percent("sound/"+row))))}
	# UI 크기: the original's own block over the row (Btn_Block) on a device
	# that keeps the full scale.
	spec[p+"Content_1/UIScale/Btn_Block"]={"visible":true,"activate":Callable(self,"_scale_blocked")}
	spec[p+"Btn_Popup_Set_Scale"]={"visible":false}

func _notice_spec(spec: Dictionary, p: String) -> void:
	for row: String in ["Nd_Potion","Nd_Hp","Nd_Weight","Nd_Attack"]:
		var key: String="notice/"+row
		var sound: bool=row_value(key+"/Btn_Sound")=="on"
		spec[p+row+"/Btn_Sound"]={"title":"알림음 On" if sound else "알림음 Off","activate":Callable(self,"choose").bind(key+"/Btn_Sound","off" if sound else "on")}
		if Prefs.SLIDERS.has(key):spec[p+row+"/Label_Volume"]={"role":"source_text","text":str(Prefs.SLIDERS[key].format) % Prefs.slider_amount(key)}

func _info_spec(spec: Dictionary) -> void:
	var p: String="Option_Tab_Info/"
	var owner: Object=world()
	var name: String=str(owner.get("character_display_name")) if owner!=null and owner.get("character_display_name") is String and not str(owner.get("character_display_name")).is_empty() else str(owner.get("job_class") if owner!=null else "")
	spec[p+"LeftContents/CharacterName/Text_Desc"]={"role":"source_text","text":name}
	spec[p+"LeftContents/Current_Account/Text_Desc"]={"role":"source_text","text":"이 기기에 저장"}
	spec[p+"LeftContents/Login_Account"]={"exclude":true}
	spec[p+"LeftContents/Btn_Withdrawal"]={"activate":Callable(self,"_details_requested")}
	spec[p+"LeftContents/Btn_Withdrawal/Label"]={"role":"source_text","text":"세부 설정"}
	var version: String=str(ProjectSettings.get_setting("application/config/version",""))
	# 버전 정보: the project version, then the installed UI add-on (two lines
	# of the authored 500x45 text).
	var pack_info: Dictionary=PackVersion.describe(str(_pack.get("manifest_sha256")) if _pack!=null else "",_pack.get("manifest").get("scenes",{}) if _pack!=null and _pack.get("manifest") is Dictionary else null)
	spec[p+"RightContents/Version/Text_Desc"]={"role":"source_text","text":version_text(version,pack_info,preload("res://scripts/ui/item_icon_resource_status.gd").check(true))}
	spec[p+"RightContents/Coupon/TextField"]={"role":"source_text_field","editor":_editor()}
	spec[p+"RightContents/Coupon/Btn_Confirm"]={"activate":Callable(self,"_coupon_requested")}
	# 업적 (Google achievements) is authored hidden.
	spec[p+"RightContents/Achievement"]={"exclude":true}
	# 결제 (Google payment account) is authored in the same place as 접속 종료;
	# this game has no payment account.
	spec[p+"RightContents/Google"]={"exclude":true}
	# The authored logo lies over the coupon field.
	spec[p+"RightContents/Logo"]={"exclude":true}
	spec[p+"RightContents/Contact/Btn_Select"]={"activate":Callable(self,"_lobby_requested")}
	# 로그아웃 and 캐릭터 선택 share one place in the authored row; 로그아웃
	# is the same return to the character lobby (no account to sign out of).
	spec[p+"RightContents/Contact/Btn_Logout"]={"exclude":true}
	spec[p+"RightContents/Btn_Credit"]={"activate":Callable(self,"_say").bind("원작 리니지M의 리소스를 사용한 오프라인 RPG입니다")}

## --- Fill: the left menu, the sliders and the list scrolls -----------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_sliders.clear()
	var volume_area: bool=false
	if tab=="sound":volume_area=_volume_touch_area(root,out)
	var menu: Dictionary={"ok":true}
	if tab=="control":
		menu=_fill_menu(root,out)
		if not menu.get("ok",false):return menu
	var sliders: int=0
	if tab!="info":
		for found: Dictionary in controls(tab):
			if found.kind=="slider" and _mount_slider(root,out,found):sliders+=1
		for list: String in _scrolled_lists():_register_scroll(root,out,str(TABS[tab][2])+"/"+list)
	var help_raised: bool=_raise_help(root,out)
	return {"ok":true,"help_raised":help_raised,"tab":tab,"volume_area":volume_area,"sliders":sliders,"hunt_page":hunt_page if tab=="control" else ""}

func _scrolled_lists() -> Array:
	match tab:
		"control":return [_hunt_list()]
		"output":return ["ListView_1","ListView_2"]
		"game","notice":return ["ListView"]
	return []

## Option_Tab_Hunt's left ListView_Button: one Trade_List_Button per page.
func _fill_menu(root: Node2D, out: Dictionary) -> Dictionary:
	if not _pack.manifest.get("scenes",{}).has(MENU_ROW):return {"ok":true,"menu":"missing"}
	var rows: Array=[]
	for entry: Array in HUNT_PAGES:
		var on: bool=entry[0]==hunt_page
		var spec: Dictionary={}
		spec["Btn_Normal"]={"visible":not on,"activate":Callable(self,"_hunt_page_requested").bind(str(entry[0]))}
		spec["Btn_Pressed"]={"visible":on,"activate":Callable(self,"_hunt_page_requested").bind(str(entry[0]))}
		spec["Btn_Normal/Label"]={"role":"source_text","text":str(entry[1])}
		spec["Btn_Pressed/Label"]={"role":"source_text","text":str(entry[1])}
		for icon: String in ["Btn_Normal/Icon","Btn_Pressed/Icon","Btn_Pressed/Img_World","Nd_Star"]:spec[icon]={"exclude":true}
		rows.append({"member":MENU_ROW,"spec":spec})
	return _fill_list(root,out,"Option_Tab_Hunt/ListView_Button",rows)

## The authored rows of a list scroll with a drag (the content starts with its
## first row at the top: the layout's inner position).
func _register_scroll(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not node is Node2D or not node.has_meta("source_list_content") or not node.has_meta("source_list_layout"):return
	var content: Node2D=node.get_meta("source_list_content")
	var layout: Dictionary=node.get_meta("source_list_layout")
	var extent: Vector2=_node_size(out,suffix)
	var inner: Vector2=layout.get("inner_size",extent)
	if inner.y<=extent.y:return
	_scrolls[located.key]={"content":content,"min":-(inner.y-extent.y),"value":0.0,"base":content.position.y}

func _scrolled(key: String) -> void:
	var state: Dictionary=_scrolls.get(key,{})
	if state.has("base") and is_instance_valid(state.content):(state.content as Node2D).position.y=float(state.base)+float(state.value)

## List rows carry z_index = row index (sprite_scene), which would draw them
## over the help popup that follows the page; the open popup is lifted above.
func _raise_help(root: Node2D, out: Dictionary) -> bool:
	if _help.is_empty():return false
	# Only while a help popup is open (one find per restage, not per frame).
	var node: Node=root.find_child(_help,true,false)
	if not node is Node2D:return false
	(node as Node2D).z_index=100
	return true

func _mount_slider(root: Node2D, out: Dictionary, found: Dictionary) -> bool:
	var path: String=str(found.path)
	var suffix: String=str(TABS[tab][2])+"/"+path
	var located: Dictionary=_locate(root,out,str(TABS[tab][2])+"/"+path.substr(0,path.rfind("/")))
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not node is Node2D:return false
	# A Panel's children sit on its content origin (lower-left corner).
	var host: Node2D=(node as Node2D).get_node_or_null("SourceContentOrigin") if (node as Node2D).has_node("SourceContentOrigin") else node
	var project: Dictionary=_page_record(path)
	var record: Dictionary=_read_stage_tree(str(found.member))
	var children: Array=record.get("children",[])
	if children.is_empty() or project.is_empty():return false
	var options: Dictionary=children[0].get("options",{})
	var size: Array=_widget(children[0]).get("size",[320,22])
	var at: Array=_widget(project).get("position",[0,0])
	var slider:=OptionSlider.new()
	var list_key: String=_outer_list(out,suffix)
	var pass_drag: Callable=Callable(self,"_list_input").bind(list_key) if not list_key.is_empty() else Callable()
	if not slider.setup(_pack,options,Vector2(float(size[0]),float(size[1])),slider_percent(str(found.key)),pass_drag):
		slider.free()
		return false
	slider.position=Vector2(float(at[0]),-float(at[1]))
	slider.changed.connect(_slider_changed.bind(str(found.key)))
	host.add_child(slider)
	# The row's Img_Disabled (a touch panel shown while the row is Off) stays
	# above the slider, as it covers the authored slider.
	var cover: Dictionary=_locate(root,out,str(TABS[tab][2])+"/"+path.substr(0,path.rfind("/"))+"/Img_Disabled")
	var disabled: Variant=cover.player.source_nodes.get(cover.offset) if cover.get("ok",false) else null
	if disabled is Node2D and (disabled as Node2D).get_parent()==host:host.move_child(slider,(disabled as Node2D).get_index())
	_sliders[str(found.key)]=slider
	return true

## The original record of the current page's node at `path`.
func _page_record(path: String) -> Dictionary:
	var node: Dictionary=_read_stage_tree("UI/Option/"+str(TABS[tab][2])+".csb")
	for part: String in path.split("/"):
		var next: Dictionary={}
		for child: Dictionary in node.get("children",[]):
			if str(_widget(child).get("name",""))==part:
				next=child
				break
		if next.is_empty():return {}
		node=next
	return node

func _outer_list(out: Dictionary, suffix: String) -> String:
	for list: String in _scrolled_lists():
		var prefix: String=str(TABS[tab][2])+"/"+list+"/"
		if suffix.begins_with(prefix):
			for key: String in out:
				if key.ends_with("/"+str(TABS[tab][2])+"/"+list):return key
	return ""

func slider(key: String) -> Node2D:
	return _sliders.get(key)

## A slider row's percent (its TWILIGHT owner's when it has one).
func slider_percent(key: String) -> int:
	if UNSUPPORTED.has(key):return 0
	match key:
		MASTER_VOLUME_KEY:return roundi(volume())
		POTION_KEY:return int(potion_settings().hp_percent)
	return Prefs.slider(key)

func _slider_changed(percent: int, final: bool, key: String) -> void:
	var text: String=""
	var amount: int=0
	if UNSUPPORTED.has(key):
		if final:
			_say(UNSUPPORTED_TEXT)
			_stage.call_deferred()
		return
	match key:
		MASTER_VOLUME_KEY:
			text=str(volume_step(float(percent)))
			if final:_store_volume(float(percent))
		POTION_KEY:
			amount=clampi(percent,5,95)
			text="%d%%" % amount
			if final:_store_potion({"hp_percent":amount},false)
		_:
			var spec: Dictionary=Prefs.SLIDERS.get(key,{"min":0,"max":100,"format":"%d"})
			amount=int(round(lerpf(float(spec.min),float(spec.max),float(percent)/100.0)))
			text=str(volume_step(float(percent))) if key.begins_with("sound/") else str(spec.format) % amount
			if final:
				Prefs.store(key+"#slider",percent)
				_apply(key)
	var label: String="Label_Volume" if key.begins_with("notice/") else "Text_Volume"
	_set_text(str(TABS[tab][2])+"/"+key.substr(key.find("/")+1)+"/"+label,text)
	if final and key.ends_with("Panel_Hp_Minimum") or final and key.ends_with("Panel_Mp"):_stage()

func _set_text(suffix: String, text: String) -> void:
	if not is_open():return
	var located: Dictionary=_locate(_scene,_out,suffix)
	if located.get("ok",false):located.player.set_bound_text(located.offset,text)

## --- Taps -------------------------------------------------------------------------

## A switch, pair, group item or popup pick: stores `value` for `key`'s row
## (its TWILIGHT owner when it has one) and applies it.
func choose(key: String, value: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var canonical: String=_canonical(key)
	if UNSUPPORTED.has(canonical):return _say(UNSUPPORTED_TEXT)
	match canonical:
		POTION_KEY:return _store_potion({"hp_enabled":value=="on"})
		SIMPLE_KEY:return _simple_objects_pressed(value=="on")
		NPC_NAMES_KEY:return _npc_names_pressed(value=="on")
		RETURN_KEY:return _regional_return_pressed(value=="on")
		Prefs.QUEST_FIRST_KEY,QUEST_RANK_KEY:return _say("퀘스트는 수락하면 바로 완료되어 우선할 퀘스트 몬스터가 없습니다")
		QUALITY_KEY:
			_store_visual({"effect_detail":"low" if value=="Low" else "full"})
			Prefs.store(canonical,value)
		FRAME_SKIP_KEY:_store_visual({"limit_effect_count":value=="on"})
		FLASH_KEY:_store_visual({"reduced_motion":value=="on"})
		_:
			if not Prefs.store(canonical,value):return _say("설정을 저장하지 못했습니다")
	_apply(canonical)
	_popup=""
	var staged: Dictionary=_stage()
	staged["key"]=canonical
	staged["value"]=row_value(canonical)
	return staged

## A Btn_CheckBox choice: its popup when it has one, else the next choice.
func _choice_pressed(key: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if UNSUPPORTED.has(_canonical(key)) and _popup!=key:return _say(UNSUPPORTED_TEXT)
	if POPUPS.has(key):
		_popup="" if _popup==key else key
		var staged: Dictionary=_stage()
		staged["popup"]=_popup
		return staged
	var found: Dictionary=_control(key)
	var choices: Array=found.get("choices",[])
	if choices.is_empty():return {"ok":false,"handled":true}
	var values: Array[String]=[]
	for choice: String in choices:values.append(_value_name(choice))
	var current: int=values.find(row_value(key,found.get("default","")))
	return choose(key,values[(current+1)%values.size()])

func _popup_choose(owner: String, value: String) -> Dictionary:
	_popup=""
	return choose(owner,value)

## A single button of a row.
func action(key: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if HELP_BUTTONS.has(key):
		_help=str(HELP_BUTTONS[key])
		var staged: Dictionary=_stage()
		staged["help"]=_help
		return staged
	if RESET_ACTIONS.has(key):return _quickslot_reset(str(RESET_ACTIONS[key]))
	if key in PAD_MOVE_ACTIONS:return _say("버추얼 패드는 화면 왼쪽 아래의 기본 위치에 고정되어 있습니다")
	return _say(UNSUPPORTED_TEXT)

func _help_closed() -> Dictionary:
	_help=""
	return _stage()

func _scale_blocked() -> Dictionary:
	return _say("UI 크기는 이 기기 화면에 맞춘 100%로 고정됩니다")

func _hunt_page_requested(page: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if page==hunt_page:return {"ok":true,"same":true}
	hunt_page=page
	_popup=""
	return _stage()

## 퀵 슬롯 초기화 (every slot), 개별 초기화 (every slot's 자동 사용) and 커스텀
## 슬롯 초기화 (the slot pages) through the existing quickslot edits. The
## original dialog reviews the exact slot state. Older standalone hosts
## without a dialog retain their timed two-tap confirmation.
func _quickslot_reset(kind: String) -> Dictionary:
	var owner: Object=hud()
	var host: Object=world()
	if owner==null or not owner.has_signal("quickslot_edit_requested") or host==null:return _say("지금은 퀵 슬롯을 초기화할 수 없습니다")
	if owner.has_method("confirm_source_action"):
		var message: String={"clear":"퀵 슬롯에 등록된 모든 항목을 해제하시겠습니까?","auto_off":"모든 퀵 슬롯의 자동 사용을 해제하시겠습니까?","pages":"퀵 슬롯 페이지를 첫 페이지로 되돌리시겠습니까?"}[kind]
		if not is_open():return _say("설정을 다시 열어 주세요")
		var apply: Callable=Callable(self,"_confirmed_reset").bind(kind,_scene.get_instance_id(),host.quickslots.duplicate(true))
		var dialog: Variant=owner.call("confirm_source_action","퀵 슬롯 초기화",message,"초기화",apply,true)
		return {"ok":is_instance_valid(dialog),"handled":true,"review":kind}
	var now: int=Time.get_ticks_msec()
	if _pending_reset!=kind or now-_pending_reset_at>CONFIRM_MSEC:
		_pending_reset=kind
		_pending_reset_at=now
		return _say({"clear":"한 번 더 누르면 퀵 슬롯에 등록된 모든 항목이 해제됩니다","auto_off":"한 번 더 누르면 모든 퀵 슬롯의 자동 사용이 해제됩니다","pages":"한 번 더 누르면 퀵 슬롯 페이지가 첫 페이지로 돌아갑니다"}[kind])
	_pending_reset=""
	return _reset_slots(kind)

func _confirmed_reset(_count: int, kind: String, scene_id: int, shown: Array) -> void:
	if not is_open() or _scene.get_instance_id()!=scene_id:return
	var host: Object=world()
	if host==null or host.get("quickslots")!=shown:
		_say("퀵 슬롯 구성이 바뀌었습니다. 다시 확인하세요")
		return
	_reset_slots(kind)

func _reset_slots(kind: String) -> Dictionary:
	var owner: Object=hud()
	var host: Object=world()
	if owner==null or host==null:return _say("설정을 다시 열어 주세요")
	var slots: Variant=host.get("quickslots")
	var count: int=(slots as Array).size() if slots is Array else 0
	match kind:
		"clear":
			for index: int in range(count):
				if not (slots[index] as Dictionary).is_empty():owner.emit_signal("quickslot_edit_requested","clear",index,-1)
		"auto_off":
			for index: int in range(count):
				if bool((slots[index] as Dictionary).get("auto",false)):owner.emit_signal("quickslot_edit_requested","auto_off",index,-1)
		"pages":
			for group: int in range(2):owner.emit_signal("quickslot_edit_requested","page",group,0)
	_say("초기화했습니다")
	return {"ok":true,"handled":true,"reset":kind}

## --- Applying the stored values ------------------------------------------------

func _apply(key: String) -> void:
	apply_saved(world(),key)

## Applies the stored rows that change the running game (all of them when
## `only` is empty): called when a row changes and once when the HUD starts.
static func apply_saved(host: Object, only: String="") -> void:
	var tree: SceneTree=Engine.get_main_loop() as SceneTree
	if only.is_empty() or only==Prefs.SCREEN_KEY:
		if tree!=null and tree.root!=null and DisplayServer.get_name()!="headless":
			tree.root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND if str(Prefs.value(Prefs.SCREEN_KEY,"Normal"))=="FullScreen" else Window.CONTENT_SCALE_ASPECT_KEEP
	if only.is_empty() or only==Prefs.FPS_KEY:
		if DisplayServer.get_name()!="headless":Engine.max_fps=Prefs.active_fps()
	if only.is_empty() or only==Prefs.PAD_KEY:
		# The host is the world (its hud) or the HUD itself (at HUD start).
		var hud_node: Object=(host if host.get("joystick")!=null else host.get("hud")) if host!=null else null
		var joystick: Variant=hud_node.get("joystick") if hud_node!=null else null
		if joystick is CanvasItem and is_instance_valid(joystick):(joystick as CanvasItem).visible=Prefs.virtual_pad()
	if (only.is_empty() or only==Prefs.CHARACTER_NAMES_KEY) and host!=null and host.has_method("set_character_names_visible"):
		host.call("set_character_names_visible",Prefs.character_names())
	if (only.is_empty() or only==Prefs.DROP_NAMES_KEY) and host!=null and host.has_method("set_drop_item_names_visible"):
		host.call("set_drop_item_names_visible",Prefs.drop_item_names())
	if (only.is_empty() or only==Prefs.CHARACTER_NICKNAMES_KEY) and host!=null and host.has_method("set_character_nicknames_visible"):
		host.call("set_character_nicknames_visible",Prefs.enabled(Prefs.CHARACTER_NICKNAMES_KEY,true))
	if only==Prefs.TARGET_MARK_KEY and host!=null and is_instance_valid(host.get("world_interactions")):
		var overlay: Variant=host.get("world_interactions").get("overlay")
		if is_instance_valid(overlay):
			overlay.emphasis=Prefs.enabled(Prefs.TARGET_MARK_KEY,true)
			overlay.refresh()
	# 효과음 is read by presentation_audio / skill_audio at each play
	# (Prefs.effect_gain_db).

func _visual(key: String, fallback: Variant) -> Variant:
	var saved:=ConfigFile.new()
	saved.load(SETTINGS_PATH)
	return saved.get_value("visual",key,fallback)

## Saves visual changes like renewal_settings and applies them.
func _store_visual(changes: Dictionary) -> bool:
	var saved:=ConfigFile.new()
	saved.load(SETTINGS_PATH)
	for key: String in changes:saved.set_value("visual",key,changes[key])
	if SAVE_WRITER.write_text(SETTINGS_PATH,saved.encode_to_text())!=OK:
		_say("설정을 저장하지 못했습니다")
		return false
	if changes.has("reduced_motion"):preload("res://scripts/ui/renewal_theme.gd").set_reduced_motion(bool(changes.reduced_motion))
	var owner: Object=world()
	if owner!=null and owner.has_method("apply_presentation_settings"):
		owner.call("apply_presentation_settings",{"impact_intensity":clampf(float(saved.get_value("visual","impact_intensity",.85)),0.0,1.0),"reduced_motion":bool(saved.get_value("visual","reduced_motion",false)),"effect_detail":saved.get_value("visual","effect_detail","full"),"limit_effect_count":bool(saved.get_value("visual","limit_effect_count",false)),"hide_doll":saved.get_value("visual","hide_doll",false)})
	return true

func _regional_return() -> bool:
	var owner: Object=world()
	return owner!=null and owner.has_method("get_regional_return_enabled") and bool(owner.call("get_regional_return_enabled"))

func _regional_return_pressed(enabled: bool) -> Dictionary:
	var owner: Object=world()
	if owner==null or not owner.has_method("set_regional_return_enabled"):return _say("귀환 주문서 자동 변경을 바꿀 수 없습니다")
	owner.call("set_regional_return_enabled",enabled)
	var staged: Dictionary=_stage() if is_open() else {"ok":true,"handled":true}
	staged["value"]=row_value(RETURN_KEY)
	return staged

func _player_values() -> Dictionary:
	var shown: Object=hud()
	var published: Variant=shown.get("character_state") if shown!=null else null
	if published is Dictionary and published.has("max_hp"):return {"max_hp":int(published.max_hp),"max_mp":int(published.get("max_mp",0))}
	var owner: Object=world()
	var player: Variant=owner.get("player") if owner!=null else null
	if not player is Object or not is_instance_valid(player):return {}
	return {"max_hp":int(player.get("max_hp")) if player.get("max_hp")!=null else 0,"max_mp":int(player.get("max_mp")) if player.get("max_mp")!=null else 0}

## --- TWILIGHT owners kept from the first connection -----------------------------

## The existing HP 회복제 auto-use setting (World.get_consumable_auto_settings).
func potion_settings() -> Dictionary:
	var owner: Object=world()
	return POLICY.normalize(owner.call("get_consumable_auto_settings") if owner!=null and owner.has_method("get_consumable_auto_settings") else {})

static func next_potion_percent(percent: int) -> int:
	var next: int=percent+POTION_STEP if percent%POTION_STEP==0 else ceili(float(percent)/float(POTION_STEP))*POTION_STEP
	return POTION_STEP if next>90 else next

## 오브젝트 간소화 출력: on when both existing low-effect settings are on.
static func simple_objects() -> bool:
	var saved:=ConfigFile.new()
	saved.load(SETTINGS_PATH)
	return str(saved.get_value("visual","effect_detail","full"))=="low" and bool(saved.get_value("visual","limit_effect_count",false))

## The 배경음 row's Bg is not a touch node in Option_Tab_Sound: a transparent
## touch area over the row's own Bg steps the volume (a tap off the slider).
func _volume_touch_area(root: Node2D, out: Dictionary) -> bool:
	var located: Dictionary=_locate(root,out,"Content_0/BackgroundSound/Bg")
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	var origin: Variant=node.get_node_or_null("SourceContentOrigin") if is_instance_valid(node) else null
	if not origin is Node2D:return false
	var size: Vector2=_node_size(out,"Content_0/BackgroundSound/Bg")
	var area:=Control.new()
	area.name="OptionVolumeTouchArea"
	area.position=Vector2(0.0,-size.y)
	area.size=size
	area.mouse_filter=Control.MOUSE_FILTER_STOP
	area.gui_input.connect(_volume_area_input)
	(origin as Node2D).add_child(area)
	return true

var _volume_press: Vector2=Vector2.INF

func _volume_area_input(event: InputEvent) -> void:
	var touch: bool=event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)
	if not touch:return
	if event.pressed:
		_volume_press=event.position
		return
	var moved: bool=_volume_press.is_finite() and _volume_press.distance_to(event.position)>12.0
	_volume_press=Vector2.INF
	if not moved:_volume_pressed.call_deferred()

func _editor() -> LineEdit:
	if not is_instance_valid(_coupon_editor):
		_coupon_editor=preload("res://scripts/ui/native_touch_line_edit.gd").new()
		_coupon_editor.name="OptionCouponInput"
		_coupon_editor.max_length=32
		_coupon_editor.visible=false
		_coupon_editor.text_submitted.connect(_coupon_requested.unbind(1))
		var parent: Object=_parent.get_ref() if _parent!=null else null
		if parent is Node:(parent as Node).add_child(_coupon_editor)
	return _coupon_editor

func _restore_coupon_editor(_failure: Dictionary, field: Node2D) -> void:
	if not is_instance_valid(field) or field != _coupon_field:
		return
	# The source field released the editor because its font cannot draw
	# the entered character. Clear it before mounting the same editor again.
	_coupon_editor.clear()
	field.attach_editor(false)
	_say("올바르지 않은 코드입니다")

func _tab_requested(name: String) -> Dictionary:
	if name==tab:return {"ok":true,"same":true}
	if name not in CONNECTED:return {"ok":true,"handled":false,"inert_tab":name}
	_pending_reset=""
	tab=name
	_popup=""
	_help=""
	return _stage()

## 환경: the master volume one step up (10 wraps to 0), saved like renewal_settings.
func _volume_pressed() -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	var step: int=(volume_step(volume())+1)%11
	var stored: Dictionary=_store_volume(float(step*10))
	if not stored.get("ok",false):return stored
	var staged: Dictionary=_stage()
	staged["volume"]=float(step*10)
	return staged

func _store_volume(level: float) -> Dictionary:
	var saved:=ConfigFile.new()
	saved.load(SETTINGS_PATH)
	saved.set_value("audio","volume",level)
	if SAVE_WRITER.write_text(SETTINGS_PATH,saved.encode_to_text())!=OK:return _say("설정을 저장하지 못했습니다")
	if AudioServer.get_bus_count()>0:
		AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.001,level/100.0)))
		AudioServer.set_bus_mute(0,bool(saved.get_value("audio","muted",false)) or level<=0.0)
	return {"ok":true,"volume":level}

## 조작 · 물약 자동 사용 On / Off: the existing HP 회복제 auto-use switch.
func _potion_enabled(enabled: bool) -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	return _store_potion({"hp_enabled":enabled})

## The HP ratio one step up (the slider's tap stepping).
func _potion_percent_pressed() -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	return _store_potion({"hp_percent":next_potion_percent(int(potion_settings().hp_percent))})

func _store_potion(change: Dictionary, restage: bool=true) -> Dictionary:
	var owner: Object=hud()
	if owner==null or not owner.has_signal("consumable_auto_settings_changed"):return _say("지금은 물약 자동 사용을 바꿀 수 없습니다")
	var settings: Dictionary=potion_settings()
	settings.merge(change,true)
	# The same path as the TWILIGHT 소모품 자동 사용 screen (World saves it).
	owner.emit_signal("consumable_auto_settings_changed",POLICY.normalize(settings))
	var staged: Dictionary=_stage() if restage and is_open() else {"ok":true,"handled":true}
	staged["potion"]=potion_settings()
	return staged

## 출력 · 오브젝트 간소화 출력: saved and applied like renewal_settings.
func _simple_objects_pressed(enabled: bool) -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	if not _store_visual({"effect_detail":"low" if enabled else "full","limit_effect_count":enabled}):return {"ok":false,"handled":true}
	var staged: Dictionary=_stage() if is_open() else {"ok":true,"handled":true}
	staged["simple_objects"]=enabled
	return staged

## 출력 · NPC 이름 출력: the existing town NPC / map marker names (saved under
## interface/npc_names and applied by World.set_npc_names_visible).
static func npc_names() -> bool:
	var saved := ConfigFile.new()
	saved.load(SETTINGS_PATH)
	return bool(saved.get_value("interface","npc_names",true))

func _npc_names_pressed(enabled: bool) -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	var owner: Object=world()
	if owner==null or not owner.has_method("set_npc_names_visible"):return _say("NPC 이름 표시를 바꿀 수 없습니다")
	var saved := ConfigFile.new()
	saved.load(SETTINGS_PATH)
	saved.set_value("interface","npc_names",enabled)
	if SAVE_WRITER.write_text(SETTINGS_PATH,saved.encode_to_text())!=OK:return _say("설정을 저장하지 못했습니다")
	owner.call("set_npc_names_visible",enabled)
	var staged: Dictionary=_stage() if is_open() else {"ok":true,"handled":true}
	staged["npc_names"]=enabled
	return staged

func _coupon_requested() -> Dictionary:
	var owner: Object=world()
	if owner==null or not owner.has_method("redeem_promo_code"):return _say("지금은 쿠폰을 사용할 수 없습니다")
	var editor := coupon_editor() as LineEdit
	if editor != null:
		editor.apply_ime()
	var code: String=editor.text.strip_edges() if editor != null else ""
	if code.is_empty():return _say("쿠폰 번호를 입력해 주세요")
	var result: Dictionary=owner.call("redeem_promo_code",code)
	if bool(result.get("ok",false)):
		editor.clear()
		_say("지급 완료 · 다이아 %d · 아데나 %d" % [int(result.get("diamond_gain",0)),int(result.get("gold_gain",0))])
	else:_say(str(result.get("reason","쿠폰을 사용할 수 없습니다")))
	return {"ok":bool(result.get("ok",false)),"handled":true,"coupon":result}

func _lobby_requested() -> Dictionary:
	var owner: Object=world()
	if owner==null or not owner.has_method("return_to_character_lobby"):return _say("캐릭터 선택으로 돌아갈 수 없습니다")
	close()
	return {"ok":true,"lobby":owner.call("return_to_character_lobby")}

func _details_requested() -> Dictionary:
	var owner: Object=hud()
	if owner==null or not owner.has_method("open_settings_info"):return _say("세부 설정을 열 수 없습니다")
	close()
	owner.call("open_settings_info",false,false)
	return {"ok":true,"routed":"settings_details"}

func _say(text: String) -> Dictionary:
	var owner: Object=hud()
	if owner!=null and owner.has_method("show_message"):owner.call("show_message",text)
	return {"ok":false,"handled":true,"message":text}
