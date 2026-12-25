extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 문양 window: Symbol_All (frame, title, close, 축복 포인트,
## the seven god tabs 에바·파아그리오·마프르·사이하·그랑카인·아인하사드·실렌)
## with the selected god's Symbol_Tap_<god> page (its 30 Enchant parts play
## the original On_Loop / Off clips up to the current stage), Symbol_Percent
## (+1 / +2 / +3 단계 odds), Symbol_Listview_Buff (강화 횟수, Symbol_Grade
## playing its Grade_<n> clip, the option rows as Symbol_List_Buff: each
## stage option and the 절대 옵션 I~V rows with their point / key buttons)
## and the Nd_Button actions 문양 강화 / 5회, 확률 변경, 확률, 강화 초기화,
## 강화 정보 저장, 강화 복구 and 축복 포인트 상점 (축복의 열쇠).
## Every quote, cost, roll and save is the existing world.growth runtime
## (quote -> HUD confirmation -> execute), the same requests as the growth
## view. The committed results drive the Symbol_All charge, step flash and
## finish clips and the selected page's Enchant parts. Bt_Compose_Touch lets
## the player reveal the saved result immediately.
## Btn_HelpBox
## opens the original Symbol_Popup_Help (source_main_help_box).
## Btn_Probability opens source_main_symbol_probability_popup.gd.
const ProbabilityPopup=preload("res://scripts/ui/original_ui/source_main_symbol_probability_popup.gd")
const ROOT="UI/Symbol/Symbol_All.csb"
const ROW="UI/Symbol/Symbol_List_Buff.csb"
const PERCENT="UI/Symbol/Symbol_Percent.csb"
const BUFF_LIST="UI/Symbol/Symbol_Listview_Buff.csb"
const GRADE="UI/Symbol/Symbol_Grade.csb"
const REVEAL_TOUCH="UI/Symbol/Bt_Compose_Touch.csb"
const ENHANCEMENT_MOTION="SymbolEnhancementMotion"
const ENHANCEMENT_PROMPT="SymbolEnhancementPrompt"
## growth emblem id -> original tab / page name.
const GODS={"eva":"Eva","paagrio":"Paagrio","maphr":"Maphr","sayha":"Sayha","grankain":"Grankain","einhasad":"Einhasad","shilen":"Silen"}
const PARTS: int=30
const ATTEMPT_LIMIT: int=20
const OPTION_LIST="Symbol_Listview_Buff/Nd_Buff/ListView"
const OPTION_OVERSCAN: int=1
const GRADE_PART="Symbol_Listview_Buff/Symbol_Grade"
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const PACK_VERSION=preload("res://scripts/ui/original_ui/source_ui_pack_version.gd")
const REOPEN_SECONDS: float=2.0
const RELEASE_PROJECT_NODES_PER_FRAME: int=64
## UIStaticTextData_Korean SYMBOL_ALL\ND_BUTTON\BTN_UPGRADE\DISABLED\LABEL (the
## scene's own text is an older "제 작").
const UPGRADE_LABEL="문양 강화"
## UIStaticTextData_Korean SYMBOL_POPUP_HELP\ND_POPUP_HELP\ND_TEXT\LABEL_<n>:
## the lines whose text in the scene is older.
const HELP_TEXTS: Dictionary={
	"Nd_Text/Label_1":"1. 축복 포인트로 문양을 강화할 수 있습니다.",
	"Nd_Text/Label_2":"2. 강화는 '1회 강화' 와 '5회 강화' 중 선택하여 강화할 수 있습니다.",
	"Nd_Text/Label_3":"3. '확률 변경' 기능을 사용하여 강화 확률을 변경할 수 있습니다.",
	"Nd_Text/Label_4":"4. '5회 강화' 시 변경된 확률은 무시되며 기본 확률로 강화됩니다.",
	"Nd_Text/Label_4_1":"   ※ 기본 확률은 각 강화 단계에서 확률 변경전 표시되는 확률입니다.",
	"Nd_Text/Label_6":"6. 문양의 강화 단계에 따라 옵션을 획득할 수 있습니다.",
	"Nd_Text/Label_7":"7. 초기화 시 강화에 사용한 축복 포인트는 모두 돌려받습니다.",
	"Nd_Text/Label_8":"8. 문양을 30단계까지 완성하면 '절대 옵션'을 강화할 수 있습니다.",
	"Nd_Text/Label_9":"9. '절대 옵션'은 축복 포인트(정해진 확률), 축복의 열쇠(확정)로 강화할 수 있습니다.",
	"Nd_Text/Label_10":"10. 문양을 30단계까지 완성하면 '강화 초기화' 기능을 사용할 수 없습니다.",
}
var selected: String="eva"
var _next_spec: Dictionary={}
var _shown_spec: Dictionary={}
var _shown_options: Array=[]
## The option texts of each god: they change only with the definitions.
var _wording: Dictionary={}
var _wording_of: Array=[]
var _option_views: Dictionary={}
var _option_scroll: String=""
var _reveal_stages: Array[int]=[]
var _revealed_stage: int=0
var _reveal_message: String=""
var _reveal_press: int=-2
var _parked_scene: Node2D
var _parked_pack_root: String=""
var _open_generation: int=0
var _probability_popup: RefCounted

func required_members() -> Array[String]:
	return [ROOT,ROW,PERCENT,BUFF_LIST,GRADE]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("growth") if owner!=null else null

func open(parent: Node, id: String="") -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or runtime.get("config")==null or runtime.config.get("emblems",[]).is_empty():return _fail("source_symbol_window_runtime_unavailable")
	if GODS.has(id):selected=id
	_clear_reveal()
	if _resume_scene(parent):return last_result
	return open_window(parent)

func close() -> void:
	close_probability()
	_open_generation+=1
	if is_open() and _scene.is_inside_tree() and _reveal_message.is_empty() and last_result.get("ok",false) \
			and _pack!=null and _pack.manifest_sha256==PACK_VERSION.EXPECTED_SHA256:
		if _help_box!=null:_help_box.close()
		_parked_scene=_scene
		_parked_pack_root=_pack.root
		_parked_scene.hide()
		_parked_scene.process_mode=Node.PROCESS_MODE_DISABLED
		_parked_scene.get_tree().create_timer(REOPEN_SECONDS).timeout.connect(_expire_parked_scene.bind(_open_generation))
		_scene=null
		_dragging=""
		_moved=0.0
		(_scrolls.get(_option_scroll,{}) as Dictionary).erase("pressed_row")
		return
	discard_parked_scene()
	_clear_page()
	super.close()

func _clear_page() -> void:
	_clear_reveal()
	_next_spec.clear()
	_shown_spec.clear()
	_shown_options.clear()
	_option_views.clear()
	_option_scroll=""

func _expire_parked_scene(generation: int) -> void:
	if _open_generation==generation:discard_parked_scene(true)

func discard_parked_scene(slice_release: bool=false) -> void:
	if not is_instance_valid(_parked_scene):return
	var retired: Node2D=_parked_scene
	_parked_scene=null
	_out.clear()
	_scrolls.clear()
	_open_trees={}
	_clear_page()
	if slice_release and retired.is_inside_tree():
		_release_closed_page(retired)
	else:
		retired.queue_free()

## Release can start during gameplay or in another window's opening input.
## Give that frame a chance to finish before scanning the hidden page, then
## retire whole authored projects, deepest first, within each frame's batch.
static func _release_closed_page(retired: Node2D) -> void:
	var tree: SceneTree=retired.get_tree()
	await tree.process_frame
	if not is_instance_valid(retired) or retired.is_queued_for_deletion():return
	var projects: Array[Node]=retired.find_children("*","Node2D",true,false).filter(func(node: Node) -> bool:return node is Scene)
	projects.reverse()
	var used: int=0
	for project: Node in projects:
		if not is_instance_valid(project):continue
		var authored: int=maxi(1,project.source_nodes.size())
		if used>0 and used+authored>RELEASE_PROJECT_NODES_PER_FRAME:
			await tree.process_frame
			if not is_instance_valid(retired) or retired.is_queued_for_deletion():return
			used=0
		if is_instance_valid(project):project.queue_free()
		used+=authored
	await tree.process_frame
	if is_instance_valid(retired):retired.queue_free()

func _resume_scene(parent: Node) -> bool:
	if not is_instance_valid(_parked_scene):return false
	if _parked_scene.get_parent()!=parent or _pack.root!=_parked_pack_root \
			or _pack.manifest_sha256!=PACK_VERSION.EXPECTED_SHA256 or last_result.filled.get("selected")!=selected:
		discard_parked_scene(true)
		return false
	_scene=_parked_scene
	_parked_scene=null
	# A fresh open has current quotes, a list at the beginning and the first
	# authored frame in each part. Keep the old controls hidden until these hold.
	if _update_progress_bindings():
		_scroll_to(_option_scroll,0.0)
		if last_result.get("ok",false):
			last_result.filled.clips=_start_parts(_scene,_out,int(last_result.filled.stage))
			_scene.process_mode=Node.PROCESS_MODE_INHERIT
			_scene.show()
			return true
	_clear_page()
	super.close()
	return false

func refresh() -> Dictionary:
	# Result presentation owns this scene until it reveals the committed state.
	return last_result if is_open() and not _reveal_message.is_empty() else super.refresh()

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var p: Dictionary=runtime.progress(selected)
	var stage: int=int(p.stage)
	var spec: Dictionary={}
	for name: String in ["Bt_Compose_Touch","Symbol_OptionFX_Fullscreen_Layout","Fx_Registration","ProjectNode_1","Nd_Fx","Nd_Reset_Fx","Nd_Reset_Fx_Ein","Panel_1","Nd_Option_Fx","FullFrameType_A/Fx_Img_BG_Particle","Fx_Img_BG_Particle"]:spec[name]={"exclude":true}
	for id: String in GODS:
		var god: String=GODS[id]
		var on: bool=id==selected
		# Other gods' pages stay hidden, unbuilt slots until their tab is
		# chosen (bind_lazy_project); a shown page stays mounted while open.
		spec["Symbol_Tap_"+god]={"visible":on,"defer_until_shown":true,"lazy_bind":true}
		spec["ListView_Tab/Btn_"+god]={"activate":Callable(self,"_select").bind(id)}
		spec["ListView_Tab/Btn_"+god+"/On"]={"visible":on}
		spec["ListView_Tab/Btn_"+god+"/Off"]={"visible":not on}
	# A pinned component can begin on only the clip the current stage shows.
	# An upgrade still uses the same part, enters On, then switches to On_Loop.
	if _pack!=null and _pack.manifest_sha256==PACK_VERSION.EXPECTED_SHA256:
		var parts: String="Symbol_Tap_"+str(GODS[selected])+"/Nd_Symbol/Nd_Parts/Enchant_"
		for index: int in range(1,PARTS+1):
			spec[parts+str(index)]={"playback_clip":part_clip(index,stage),"switch_playback_clip":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_TopMenu/Nd_Point/Label"]={"role":"source_text","text":_number(int(runtime.state.get("points",0)))}
	spec["Nd_Clear"]={"visible":stage>=runtime.symbol_stage_limit()}
	# Odds of +1 / +2 / +3 단계 (the runtime's current, rerolled odds).
	var odds: Array=runtime.probabilities(selected)
	var done: bool=stage>=runtime.symbol_stage_limit()
	for index: int in range(3):
		var value: float=0.0 if done or index>=odds.size() else float(odds[index])
		var panel: String="Symbol_Percent/Nd/Panel_0%d/" % (index+1)
		spec[panel+"Label_Per"]={"role":"source_text","text":"%s%%" % String.num(value,2)}
		spec[panel+"Progress"]={"role":"source_percent","percent":clampf(value,0.0,100.0)}
		spec[panel+"Label_Max"]={"visible":false}
	spec["Symbol_Listview_Buff/Nd_Buff/Nd_Num/Label_Num"]={"role":"source_text","text":"%d / %d" % [int(p.attempts),ATTEMPT_LIMIT]}
	spec[GRADE_PART]={"visible":stage>=3}
	# Actions: each quote decides the button state and its price.
	for pair: Array in [["Btn_Upgrade","enhance",1],["Btn_Upgrade_Five","enhance",5],["Btn_Change","reroll",1],["Btn_Reset","reset",1]]:
		var offer: Dictionary=runtime.quote(str(pair[1]),selected,int(pair[2]))
		var ok: bool=bool(offer.get("ok",false))
		var key: String="Nd_Button/"+str(pair[0])
		# The shown page is always `selected`: a tab change keeps the buttons.
		spec[key]={"activate":Callable(self,"_ask_selected").bind(str(pair[1]),int(pair[2])),"displaystate":ok}
		spec[key+"/Normal"]={"visible":ok}
		spec[key+"/Disabled"]={"visible":not ok}
		if str(pair[0]) in ["Btn_Upgrade","Btn_Upgrade_Five","Btn_Change"]:
			spec[key+"/Text_Price"]={"role":"source_text","text":_number(int(offer.get("points",0))) if ok else "-"}
	# 강화 정보 저장 / 복구 are authored over 강화 초기화 with touch off, for a
	# state this window does not have. Taking touches there they caught the taps
	# on 강화 초기화 and overwrote the saved record.
	for unused: String in ["Btn_Save","Btn_Repair"]:spec["Nd_Button/"+unused]={"exclude":true}
	spec["Nd_Button/Btn_Upgrade/Disabled/Label"]={"role":"source_text","text":UPGRADE_LABEL}
	# A finished symbol shows Nd_Clear in the place of 강화 초기화. The scene also
	# keeps the older Label_Complete inside the button (the only one of the two
	# in SYMBOL_ALL02): both together were unreadable.
	spec["Nd_Button/Btn_Reset"]["visible"]=not done
	spec["Nd_Button/Btn_Reset/Disabled/Label_Complete"]={"visible":false}
	spec["Nd_Button/Btn_Probability"]={"activate":Callable(self,"_probability")}
	spec["Nd_Button/Btn_Probability/Disabled"]={"visible":false}
	spec["Btn_HelpBox"]={"activate":Callable(self,"_help")}
	spec["Btn_Shop"]={"activate":Callable(self,"_ask").bind("buy_key","",1)}
	_next_spec=spec
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var p: Dictionary=runtime.progress(selected)
	var stage: int=int(p.stage)
	var clips: int=_start_parts(root,out,stage)
	var rows: Array=_option_rows(runtime,stage,p.get("absolute_grades",[]))
	var listed: Dictionary=_mount_options(root,out,rows)
	if not listed.get("ok",false):return listed
	_shown_spec=_next_spec
	return {"ok":true,"selected":selected,"stage":stage,"attempts":int(p.attempts),"rows":rows.size(),"clips":clips}

func _start_parts(root: Node2D, out: Dictionary, stage: int) -> int:
	var clips: int=0
	# The page's enchant parts follow the original clips.
	var god: String=GODS[selected]
	for index: int in range(1,PARTS+1):
		if _play(root,out,"Symbol_Tap_%s/Nd_Symbol/Nd_Parts/Enchant_%d" % [god,index],part_clip(index,stage),index<=stage)!=null:
			clips+=1
	if stage>=3 and _play(root,out,GRADE_PART,_grade_clip(stage),false)!=null:clips+=1
	return clips

static func _grade_clip(stage: int) -> String:
	return "Grade_%d" % (clampi(stage,3,PARTS)/3*3)

func _mount_options(root: Node2D, out: Dictionary, rows: Array) -> Dictionary:
	var list: Dictionary=_list(root,out,OPTION_LIST)
	if not list.get("ok",false):return list
	var geometry: Dictionary=_row_geometry(ROW)
	var height: float=geometry.size.y
	var pitch: float=height+float(_node_options(out,OPTION_LIST).get("itemMargin",0))
	if height<=0.0 or pitch<=0.0:return _fail("source_symbol_option_row_geometry_invalid")
	var used: float=float(rows.size()-1)*pitch+height if not rows.is_empty() else 0.0
	_option_scroll=list.key
	_option_views={}
	_shown_options=rows
	_scrolls[_option_scroll]={"content":list.content,"min":minf(0.0,list.size.y-used),"value":0.0,
		"size":list.size,"geometry":geometry,"pitch":pitch}
	return _sync_option_rows()

## Option rows are copies of the same authored list item. Keep the full list
## extent and row order while mounting only the viewport and its neighbors.
func _sync_option_rows() -> Dictionary:
	var list: Dictionary=_scrolls[_option_scroll]
	var size: Vector2=list.size
	var geometry: Dictionary=list.geometry
	var extent: Vector2=geometry.size
	var pitch: float=list.pitch
	var top: float=-float(list.value)
	var first: int=maxi(0,floori(top/pitch)-OPTION_OVERSCAN)
	var end: int=mini(_shown_options.size(),ceili((top+size.y)/pitch)+OPTION_OVERSCAN)
	for index: int in range(first,end):
		if _option_views.has(index):continue
		var out: Dictionary={}
		var built: Dictionary=_scene_of(ROW,_shown_options[index].spec,out,_option_scroll)
		if not built.get("ok",false):return built
		var row: Node2D=built.scene
		_forward_row_drags(row,_option_scroll,"",Callable(self,"_option_row_input").bind(index))
		_place(list.content,row,geometry,Vector2((size.x-extent.x)*0.5,size.y-extent.y-float(index)*pitch))
		_option_views[index]={"scene":row,"out":out}
	for index: int in _option_views.keys():
		if (index>=first and index<end) or index==int(list.get("pressed_row",-1)):continue
		var row: Node2D=_option_views[index].scene
		row.hide()
		row.queue_free()
		_option_views.erase(index)
	return {"ok":true}

func _option_row_input(event: InputEvent, index: int) -> void:
	var list: Dictionary=_scrolls.get(_option_scroll,{})
	if list.is_empty():return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:list.pressed_row=index
	_list_input(event,_option_scroll)
	if event is InputEventScreenTouch and (not event.pressed or event.canceled):
		list.erase("pressed_row")
		_scrolled(_option_scroll)

func _scrolled(key: String) -> void:
	if key!=_option_scroll or not _scrolls.has(key):return
	var synced: Dictionary=_sync_option_rows()
	if not synced.get("ok",false):last_result=synced

## The selected god's tree and option rows have fixed geometry. After a
## transaction update the changed bindings on those nodes. Tab changes
## and an authored binding that cannot be updated still use the normal build.
func _refresh_progress() -> Dictionary:
	var started: int=FRAME_HITCH.now()
	var result: Dictionary=last_result if _update_progress_bindings() else _stage()
	FRAME_HITCH.detail("growth.symbol_progress",started)
	return result

func _update_progress_bindings() -> bool:
	var rendered: Dictionary=last_result.get("filled",{})
	if not is_open() or rendered.get("selected")!=selected:return false
	var runtime: Object=_runtime()
	var progress: Dictionary=runtime.progress(selected)
	var stage: int=int(progress.stage)
	var previous: int=int(rendered.stage)
	var rows: Array=_option_rows(runtime,stage,progress.get("absolute_grades",[]))
	if rows.size()!=_shown_options.size():return false
	var updated: Dictionary=_spec()
	if not _apply_changed_bindings(_scene,_out,_shown_spec,updated):return false
	for index: int in _option_views:
		var view: Dictionary=_option_views[index]
		if not _apply_changed_bindings(view.scene,view.out,_shown_options[index].spec,rows[index].spec):return false
	for index: int in range(mini(previous,stage)+1,maxi(previous,stage)+1):
		var active: bool=index<=stage
		var part: String="Symbol_Tap_%s/Nd_Symbol/Nd_Parts/Enchant_%d" % [GODS[selected],index]
		if _play(_scene,_out,part,part_clip(index,stage),active)==null:return false
	if stage>=3 and mini(previous,30)/3!=mini(stage,30)/3:
		if _play(_scene,_out,GRADE_PART,_grade_clip(stage),false)==null:return false
	rendered["stage"]=stage
	rendered["attempts"]=int(progress.attempts)
	rendered["clips"]=PARTS+int(stage>=3)
	_shown_spec=updated
	_shown_options=rows
	return true

## Stage option rows then 절대 옵션 I~V. The stage rows are the god's
## original SymbolBonus rows in the original UI order: SymbolBonus.Enchant
## (stage) ascending, then SymbolBonus.UIPriority within a stage, then the
## table ID. The cache lists them by table ID, which interleaves the stage
## groups (e.g. 아인하사드: ... 27, 30, 3, 6, 9, 12, 18 ...). Label_Num is the
## original SymbolEnchant.UIText of that stage (blank for 1~2단계) and
## Label_Buff the option alone, as in the scene ("Ⅷ" / "물약 회복량 2%"); a row is
## lit (Nd_On) once the stage reaches its Enchant. 미해석: every god has 30
## UIPriority 0 rows (one per stage 1~30, e.g. 아인하사드의 축복 충전 보너스
## +3 each). No table or UI text available here says whether the client
## lists them one by one or as one summary row, so each stays its own row.
## The "· 자체 근사(설정 가능)" note of a TWILIGHT estimate is dropped on
## release screens (source_text.shown_text -> release_text.gd parentheses
## and "근사" part rules); developer builds keep it.
func _option_rows(runtime: Object, stage: int, grades: Array) -> Array:
	var rows: Array=[]
	var words: Dictionary=_words(runtime.source523)
	for line: Array in words.stages:
		rows.append({"member":ROW,"spec":_row_spec(stage>=line[0],false,line[1],line[2],{})})
	var limit: int=runtime.symbol_stage_limit()
	var max_stage: bool=limit>0 and stage>=limit
	var next_grade: int=1
	while grades.has(next_grade): next_grade+=1
	var development: bool=bool(runtime.get("development"))
	for grade: int in range(1,6):
		if not words.grades.has(grade):continue
		var opened: bool=grades.has(grade)
		var actions: Dictionary={}
		# The next unopened grade is the only native row that can be quoted.
		# Press and confirmation still obtain current terms from the runtime.
		if max_stage and not opened and (development or grade==next_grade):
			for action: String in ["absolute_chance","absolute"]:actions[action]=runtime.quote(action,selected,grade)
		# One row per original option; the first one carries the two buttons.
		var lines: Array[String]=words.grades[grade]
		for index: int in lines.size():
			rows.append({"member":ROW,"grade":grade,"spec":_row_spec(opened,true,"",lines[index],actions,grade,index==0)})
	return rows

## {stages: [[stage, numeral, text]], grades: {grade: texts}} of the shown god.
func _words(source: RefCounted) -> Dictionary:
	var state: Array=[source.get_instance_id(),source.Combat.estimates()]
	if state!=_wording_of:
		_wording.clear()
		_wording_of=state
	if _wording.has(selected):return _wording[selected]
	var stages: Array=[]
	for detail: Dictionary in stage_option_order(source.data.get("emblems",{}).get(selected,{}).get("normal",[])):
		var at: int=int(detail.row.Enchant)
		stages.append([at,source.stage_text(at),source.option_text(detail)])
	var grades: Dictionary={}
	for grade: int in range(1,6):
		if not source.absolute(selected,grade).is_empty():grades[grade]=source.absolute_lines(selected,grade)
	_wording[selected]={"stages":stages,"grades":grades}
	return _wording[selected]

## SymbolBonus rows sorted by (Enchant, UIPriority, ID); every row kept once.
static func stage_option_order(normal: Array) -> Array:
	var ordered: Array=[]
	for detail: Variant in normal:
		if detail is Dictionary and detail.get("row") is Dictionary:ordered.append(detail)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		for field: String in ["Enchant","UIPriority","ID"]:
			var left: int=int(a.row.get(field,0))
			var right: int=int(b.row.get(field,0))
			if left!=right:return left<right
		return false)
	return ordered

## Enchant_<n> of the selected page plays On_Loop for n <= stage, else Off.
static func part_clip(index: int, stage: int) -> String:
	return "On_Loop" if index<=stage else "Off"

## An unopened 절대 옵션 is the state the scene is authored in: Nd_Off, whose
## text ends before the two buttons, with the lock in place of the numeral.
## Nd_On_MaxOption (its text runs under the buttons) is the opened one.
func _row_spec(on: bool, absolute: bool, numeral: String, text: String, actions: Dictionary, grade: int=0, priced: bool=true) -> Dictionary:
	var spec: Dictionary={"Panel_List/Nd_Off":{"visible":not on},"Panel_List/Nd_On":{"visible":on and not absolute},"Panel_List/Nd_On_MaxOption":{"visible":on and absolute}}
	for state: String in ["Nd_Off","Nd_On","Nd_On_MaxOption"]:
		spec["Panel_List/"+state+"/Label_Buff"]={"role":"source_text","text":text}
		if state!="Nd_On_MaxOption":spec["Panel_List/"+state+"/Label_Num"]={"role":"source_text","text":numeral}
	var chance: bool=bool(actions.get("absolute_chance",{}).get("ok",false))
	var key: bool=bool(actions.get("absolute",{}).get("ok",false))
	var closed: bool=absolute and not on
	var shown: bool=closed and priced
	spec["Panel_List/Btn_Open"]={"visible":shown,"displaystate":chance,"activate":Callable(self,"_ask_selected").bind("absolute_chance",grade)}
	spec["Panel_List/Btn_Open/Normal"]={"visible":chance}
	spec["Panel_List/Btn_Open/Disabled"]={"visible":not chance}
	spec["Panel_List/Btn_Open_Key"]={"visible":shown,"displaystate":key,"activate":Callable(self,"_ask_selected").bind("absolute",grade)}
	spec["Panel_List/Btn_Open_Key/Normal"]={"visible":key}
	spec["Panel_List/Btn_Open_Key/Disabled"]={"visible":not key}
	spec["Panel_List/Nd_Lock"]={"visible":closed}
	return spec

func _play(root: Node2D, out: Dictionary, suffix: String, clip: String, repeat: bool) -> Node2D:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return null
	var holder: Variant=located.player.source_nodes.get(located.offset)
	var player: Variant=(holder.get_meta("source_project_player") if holder.has_meta("source_project_player") else null) if is_instance_valid(holder) else null
	if player==null or not player.play(clip,repeat).get("ok",false):return null
	return player

func _mount_enhancement_motion(scene: Node2D) -> Node2D:
	# Play the authored FX at the same origin as Symbol_All. A node-scoped
	# player keeps these tracks from ticking the whole window every frame.
	var groups: Array[String]=["Nd_Fx","Fx_Registration"]
	var scope: Array[int]=[]
	for node: Dictionary in _read_stage_tree(ROOT).get("children",[]):
		var options: Dictionary=node.get("options",{})
		var name: String=str(options.get("widgetOptions",options.get("nodeOptions",options)).get("name",""))
		if name not in groups:continue
		groups.erase(name)
		_collect_subtree(node,scope)
	if not groups.is_empty():return null
	var motion:=Scene.new()
	if not motion.configure_nodes(_pack,ROOT,scope,{}).get("ok",false):
		motion.free()
		return null
	motion.name=ENHANCEMENT_MOTION
	scene.add_child(motion)
	return motion

func _play_enhancement_motion(scene: Node2D, motion: Node2D, clip: String) -> bool:
	if motion==null or not motion.play(clip,false).get("ok",false) or not motion.playback_status().playing:
		return false
	motion.clip_finished.connect(_enhancement_motion_finished.bind(scene),CONNECT_ONE_SHOT)
	return true

func _enhancement_motion_finished(clip: String, scene: Node2D) -> void:
	if clip=="Fx_Start":_play_next_enhancement.call_deferred(scene)
	elif clip=="Fx_End":_finish_enhancement.call_deferred(scene)

func _present_enhancement(previous_stage: int, response: Dictionary) -> bool:
	var stages: Array=response.get("enhancement_stages",[])
	if not is_open() or stages.is_empty() or not _pack.manifest.get("scenes",{}).has(REVEAL_TOUCH):return false
	# The original touch panel carries the displayed skip hint. Its rectangle
	# is animated, so a stationary modal area receives the first tap as well.
	var prompt: Dictionary=_scene_of(REVEAL_TOUCH,{"Panel_Touch/Bt_Touch":{"exclude":true}}, {})
	if not prompt.get("ok",false):return false
	var scene: Node2D=_scene
	var art: Node2D=prompt.scene
	var motion: Node2D=_mount_enhancement_motion(scene)
	art.name=ENHANCEMENT_PROMPT
	scene.add_child(art)
	if art.play("Start",false).get("ok",false):
		art.clip_finished.connect(_enhancement_prompt_started.bind(scene,art),CONNECT_ONE_SHOT)
	else:art.play("Loop",true)
	var input:=Control.new()
	input.name="SymbolEnhancementTouch"
	input.position=Vector2(-800.0,-400.0)
	input.size=Vector2(1600.0,800.0)
	input.mouse_filter=Control.MOUSE_FILTER_STOP
	input.gui_input.connect(_reveal_input.bind(scene))
	scene.add_child(input)
	_reveal_stages.assign(stages)
	_revealed_stage=previous_stage
	_reveal_message=str(response.message)
	if not _play_enhancement_motion(scene,motion,"Fx_Start"): _play_next_enhancement(scene)
	return true

func _enhancement_prompt_started(clip: String, scene: Node2D, art: Node2D) -> void:
	if clip=="Start" and _scene==scene and not _reveal_message.is_empty():art.play("Loop",true)

func _play_next_enhancement(scene: Node2D) -> void:
	if not is_open() or _scene!=scene or _reveal_message.is_empty():return
	var motion: Node2D=scene.get_node_or_null(ENHANCEMENT_MOTION)
	if _reveal_stages.is_empty():
		var prompt: Node2D=scene.get_node_or_null(ENHANCEMENT_PROMPT)
		if prompt!=null:prompt.play("End",false)
		if not _play_enhancement_motion(scene,motion,"Fx_End"):_finish_enhancement(scene)
		return
	if motion!=null:motion.play("Fx_Light",false)
	var from_stage: int=_revealed_stage+1
	_revealed_stage=_reveal_stages.pop_front()
	var last: Node2D
	for index: int in range(from_stage,_revealed_stage+1):
		var part: Node2D=_play(scene,_out,"Symbol_Tap_%s/Nd_Symbol/Nd_Parts/Enchant_%d" % [GODS[selected],index],"On",false)
		if part!=null and part.playback_status().playing:last=part
	if last==null:
		_play_next_enhancement.call_deferred(scene)
		return
	last.clip_finished.connect(_enhancement_step_finished.bind(scene,from_stage,_revealed_stage),CONNECT_ONE_SHOT)

func _enhancement_step_finished(_clip: String, scene: Node2D, from_stage: int, through_stage: int) -> void:
	if not is_open() or _scene!=scene or _reveal_message.is_empty():return
	for index: int in range(from_stage,through_stage+1):
		_play(scene,_out,"Symbol_Tap_%s/Nd_Symbol/Nd_Parts/Enchant_%d" % [GODS[selected],index],"On_Loop",true)
	_play_next_enhancement.call_deferred(scene)

func _reveal_input(event: InputEvent, scene: Node2D) -> void:
	if not is_open() or _scene!=scene or _reveal_message.is_empty():return
	var index: int=-2
	if event is InputEventScreenTouch:index=event.index
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:index=-1
	if index==-2:return
	if event.pressed:
		if _reveal_press==-2:_reveal_press=index
	elif _reveal_press==index:
		if event is InputEventScreenTouch and event.canceled:_reveal_press=-2
		else:
			preload("res://scripts/ui/touch_guard.gd").hold(hud())
			_finish_enhancement(scene)

func handle_reveal_input(event: InputEvent) -> bool:
	if not is_open() or _reveal_message.is_empty():return false
	_reveal_input(event,_scene)
	return true

func _finish_enhancement(scene: Node2D) -> void:
	if not is_open() or _scene!=scene or _reveal_message.is_empty():return
	var message: String=_reveal_message
	_clear_reveal()
	_message(message)
	# The transaction already completed. Rebuild once with its final values.
	# Remove the touch area even if a resource prevents a fresh presentation.
	for name: String in ["SymbolEnhancementTouch",ENHANCEMENT_PROMPT,ENHANCEMENT_MOTION]:
		var node: CanvasItem=scene.get_node_or_null(name)
		if is_instance_valid(node):
			if node.has_method("stop"):node.call("stop")
			node.hide()
			node.queue_free()
	_refresh_progress()

func _clear_reveal() -> void:
	_reveal_message=""
	_reveal_stages.clear()
	_reveal_press=-2

## --- Actions ------------------------------------------------------------------

func _select(id: String) -> Dictionary:
	if not _reveal_message.is_empty():return {"ok":true,"ignored":true}
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if id==selected:return {"ok":true,"same":true}
	var runtime: Object=_runtime()
	# Leaving a symbol restores its base odds (the growth view's rule).
	if runtime!=null:runtime.rerolls.clear()
	var previous: String=selected
	selected=id
	var started: int=FRAME_HITCH.now()
	# Rows and the page read the same authored trees (as one _stage does).
	var trees: Variant=_stage_trees
	_stage_trees=_window_trees()
	var switched: bool=_switch_page(previous)
	_stage_trees=trees
	var result: Dictionary=last_result if switched else _stage()
	FRAME_HITCH.detail("growth.symbol_tab",started)
	return result

## A tab change in the open window: hide the previous god's page (its parts
## stop), show the chosen page (mounted on its first visit), update the
## changed bindings and rebuild only the option rows. The same nodes, clips
## and rows as a fresh build of the chosen tab; false falls back to that.
func _switch_page(previous: String) -> bool:
	var rendered: Dictionary=last_result.get("filled",{})
	if not is_open() or rendered.get("selected")!=previous or _option_scroll.is_empty() or not _scrolls.has(_option_scroll):return false
	var runtime: Object=_runtime()
	var progress: Dictionary=runtime.progress(selected)
	var stage: int=int(progress.stage)
	var phase: int=FRAME_HITCH.now()
	var updated: Dictionary=_spec()
	phase=FRAME_HITCH.detail_next("growth.symbol_tab_spec",phase)
	if not bind_lazy_project(_scene,_out,"Symbol_Tap_"+str(GODS[selected]),updated):return false
	_stop_parts(previous)
	if not _apply_changed_bindings(_scene,_out,_shown_spec,updated):return false
	phase=FRAME_HITCH.detail_next("growth.symbol_tab_page",phase)
	var rows: Array=_option_rows(runtime,stage,progress.get("absolute_grades",[]))
	phase=FRAME_HITCH.detail_next("growth.symbol_tab_option_rows",phase)
	# Option rows are copies of one authored item at fixed places. A mounted
	# row whose change is only in bound text / visibility / state keeps its
	# nodes; any other row is rebuilt by the virtual list.
	for index: int in _option_views.keys():
		var view: Dictionary=_option_views[index]
		if index<rows.size() and _same_unbound(_shown_options[index].spec,rows[index].spec) \
				and _apply_changed_bindings(view.scene,view.out,_shown_options[index].spec,rows[index].spec):continue
		if is_instance_valid(view.scene):
			view.scene.hide()
			view.scene.queue_free()
		_option_views.erase(index)
	_shown_options=rows
	var list: Dictionary=_scrolls[_option_scroll]
	list.erase("pressed_row")
	var used: float=float(rows.size()-1)*float(list.pitch)+float(list.geometry.size.y) if not rows.is_empty() else 0.0
	list.min=minf(0.0,float(list.size.y)-used)
	# The previous tab's list position, as a rebuilt window keeps it.
	list.value=clampf(float(list.get("value",0.0)),float(list.min),0.0)
	(list.content as Node2D).position.y=float(list.value)
	if not _sync_option_rows().get("ok",false):return false
	phase=FRAME_HITCH.detail_next("growth.symbol_tab_list",phase)
	_shown_spec=updated
	rendered["selected"]=selected
	rendered["stage"]=stage
	rendered["attempts"]=int(progress.attempts)
	rendered["rows"]=rows.size()
	rendered["clips"]=_start_parts(_scene,_out,stage)
	FRAME_HITCH.detail("growth.symbol_tab_parts",phase)
	return true

## A hidden page keeps its nodes, but none of its parts advances a clip.
func _stop_parts(id: String) -> void:
	var god: String=GODS[id]
	for index: int in range(1,PARTS+1):
		var located: Dictionary=_locate(_scene,_out,"Symbol_Tap_%s/Nd_Symbol/Nd_Parts/Enchant_%d" % [god,index])
		if not located.get("ok",false):continue
		var holder: Variant=located.player.source_nodes.get(located.offset)
		if is_instance_valid(holder) and holder.has_meta("source_project_player"):holder.get_meta("source_project_player").stop()

func _ask_selected(action: String, count: int) -> Dictionary:
	return _ask(action,selected,count)

## The existing quote -> confirmation -> execute of world.growth.
func _ask(action: String, id: String, count: int) -> Dictionary:
	if not _reveal_message.is_empty():return {"ok":true,"ignored":true}
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_symbol_window_runtime_unavailable")
	var offer: Dictionary=runtime.quote(action,id,count)
	if not offer.get("ok",false):
		_message(str(offer.get("message","요청할 수 없습니다")))
		return {"ok":false,"quoted":action}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_symbol_window_confirmation_unavailable")
	var revision: int=int(offer.get("revision",0))
	var day: int=int(offer.get("day",-1))
	var request_scene: Node2D=_scene
	var generation: int=_open_generation
	var was_open: bool=is_open()
	var confirm: String="confirm_source_action" if owner.has_method("confirm_source_action") else "confirm_action"
	owner.call(confirm,"문양",str(offer.message),"확인",func(_count: int) -> void:
		if was_open and (not is_open() or _scene!=request_scene or _open_generation!=generation):return
		var previous_stage: int=int(runtime.progress(id).stage) if action=="enhance" else 0
		var response: Dictionary=runtime.execute(action,id,count,revision,day)
		if action=="enhance" and response.get("ok",false) and _present_enhancement(previous_stage,response):return
		_message(str(response.get("message","")))
		if is_open():_refresh_progress())
	return {"ok":true,"quoted":action,"count":count}

func _probability() -> Dictionary:
	var runtime: Object=_runtime()
	var odds: Array=runtime.probabilities(selected) if runtime!=null else []
	var parts: PackedStringArray=[]
	for index: int in range(odds.size()):parts.append("+%d단계 %s%%" % [index+1,String.num(float(odds[index]),2)])
	if runtime!=null and _open_probability(runtime.source523.probability_rows(int(runtime.progress(selected).stage))):
		return {"ok":true,"odds":odds,"window":true}
	_message("문양 강화 확률 · "+(" · ".join(parts) if not parts.is_empty() else "완료"))
	return {"ok":true,"odds":odds}

func _open_probability(stage_rows: Array) -> bool:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if not is_open() or not parent is Node or stage_rows.is_empty():return false
	if _probability_popup==null:
		var made: RefCounted=ProbabilityPopup.new()
		if not made.configure(_pack,hud()).get("ok",false):return false
		_probability_popup=made
	return _probability_popup.open(parent,stage_rows).get("ok",false)

## The popup's scene while it is open (it owns every press), else null.
func probability_scene() -> Node2D:
	return _probability_popup._scene if _probability_popup!=null and _probability_popup.is_open() else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_probability_popup.close()
	return true

## Btn_HelpBox: the original Symbol_Popup_Help over the window.
func _help() -> Dictionary:
	var shown: Dictionary=_open_help(HelpBox.SYMBOL,HELP_TEXTS)
	if not shown.get("handled",false):_message("지금은 도움말을 볼 수 없습니다")
	return {"ok":true,"original_help":shown.get("handled",false)}
