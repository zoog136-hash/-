extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 작위 window: Title_All (frame, title, close, help) with
## the stage list (Title_List_Badge per SubTitle stage: name, its effect
## lines, achieved or locked, its numeral SubTitle.BadgeIconID and the
## background of its MainTitle.GradeID), the 누적 작위 혜택 list
## (Title_List_Benefit) and the current-title column: the MainTitle's icon
## (IconID -> Icon), its flag (SymbolID) before the flags of the titles that
## follow it (the authored sample and Fx_Up / Fx_Down show that order), and
## its own benefits (Title_List_Text, authored sample 메인 계급 혜택).
## Tapping the next stage opens the original Title_Popup_Upgrade: 일반 심사
## lists the stage's trial quests (Title_List_Upgrade_Common, selection,
## progress) with 퀘스트 수락 / 승급 심사 도전, 기부 심사 the powder cost
## (Title_List_Upgrade_Donation) with 기부 승급 도전. Every rule, roll, cost
## and save stays in world.titles (scripts/titles/title_runtime523.gd); the
## reviews go through the existing confirmation dialog.
## The popup is a scene of its own over the window, so opening, closing and
## choosing a quest leave the window's 25 stages alone. A quest's odds are the
## game's own (local_policy523.json quest_success_percent), in the authored
## label of their range (100% / 55% / 20%).
## Not connected: browsing other titles in the current-title column and the
## personal title editor (kept in the TWILIGHT view).
## The committed result opens the original letter (source_main_title_result.gd).
const ResultScreen=preload("res://scripts/ui/original_ui/source_main_title_result.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
## [original table, ID, its sentence], used as written.
const LOCKED_TEXT: Array=["UIErrorTextData_Korean",24398,"이전 작위를 달성해야 승급 심사에 도전할 수 있습니다."]
const CHALLENGE_TEXT: Array=["UIErrorTextData_Korean",24408,"승급 심사 도전 ({0}/{1})"]
const ASK_TEXT: Array=["UIErrorTextData_Korean",24418,"승급 심사에 도전하시겠습니까?"]
## Grade 1..6: the pictures of the grades 1..5 titles are named Icn_Symbol_
## Common, Rare, Unique, Legend, Epic.
const GRADES: Array[String]=["Bg_Common","Bg_Rare","Bg_Unique","Bg_Legend","Bg_Epic","Bg_Myth"]
## Icon.AssetID of the six MainTitle.IconID rows: reading the whole Icon table
## for one picture took 112 ms of the first opening.
const ICON_ASSETS: Dictionary={68998:266308,68988:266298,68978:266288,68968:266278,76648:284978,101842:383742}
const FLAGS: Array[String]=["Sp_Symbol_01","Sp_Symbol_02","Sp_Symbol_03"]
const ROOT="UI/Title/Title_All.csb"
const BADGE="UI/Title/Title_List_Badge.csb"
const BENEFIT="UI/Title/Title_List_Benefit.csb"
const TEXT="UI/Title/Title_List_Text.csb"
const COMMON="UI/Title/Title_List_Upgrade_Common.csb"
const DONATION="UI/Title/Title_List_Upgrade_Donation.csb"
const POPUP="UI/Title/Title_Popup_Upgrade.csb"
const POPUP_Z: int=100
var _popup: bool=false
var _quest: int=-1
var _popup_scene: Node2D
var _press_at: Vector2=Vector2.INF
var _popup_out: Dictionary={}
var _popup_shown: Dictionary={}
var _quest_rows: Array[Dictionary]=[]
var _result_screen: RefCounted

func required_members() -> Array[String]:
	return [ROOT,BADGE,BENEFIT,TEXT,COMMON,DONATION,POPUP]

func _root_member() -> String:
	return ROOT

## The kit reads the authored records only; no row writes into them.
func _share_stage_records() -> bool:
	return true

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("titles") if owner!=null else null

func open(parent: Node) -> Dictionary:
	var runtime: Object=_runtime()
	# Without the 523 definitions the TWILIGHT view keeps its install button.
	if runtime==null or not str(runtime.source.problem).is_empty():return _fail("source_title_definitions_unavailable")
	_popup=false
	return open_window(parent)

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Btn_Help"]={"activate":Callable(self,"_help")}
	var achieved: bool=not runtime.state.achieved.is_empty()
	spec["Nd_Symbol/Label_Title"]={"role":"source_text","text":runtime.current_name(),"visible":achieved}
	spec["Nd_Symbol/Label_Title_Disabled"]={"role":"source_text","text":runtime.current_name(),"visible":not achieved}
	spec["Nd_Symbol/Nd_Icon/Img_Disabled"]={"visible":not achieved}
	# The authored treasure box is a sample of the title's own icon.
	var icon: Dictionary=_asset_reference(int(ICON_ASSETS.get(int(_main_row(runtime).get("IconID",0)),0)))
	spec["Nd_Symbol/Nd_Icon/Icon"]={"visible":false} if icon.is_empty() else {"role":"source_asset","asset_ref":icon}
	spec["Title_List_Symbol/Nd_Symbol/Sp_Symbol_04"]={"exclude":true}
	spec["Title_Popup_Upgrade"]={"exclude":true}
	return spec

## The stage whose title the left column shows: the last one achieved, else
## the first.
static func _current_stage(runtime: Object) -> Dictionary:
	return runtime.source.stages[maxi(0,runtime.state.achieved.size()-1)]

static func _main_row(runtime: Object) -> Dictionary:
	return {} if SOURCE.not_installed() else SOURCE.row("MainTitle",int(_current_stage(runtime).get("main",0)))

## AssetView picture `id` as a "source_asset" reference; {} when it is not in
## the installed image pack.
static func _asset_reference(id: int) -> Dictionary:
	if id<=0 or not Images.resolve_asset(id).get("ok",false):return {}
	var assets: Array=SOURCE.related("AssetView","AssetId",id)
	if assets.is_empty():return {}
	var type: Dictionary=SOURCE.row("AssetType",int(assets[0].AssetTypeId))
	return {"asset_id":id,"AssetView":assets[0],"AssetType":type,"declared_path":str(type.get("Path",""))+str(assets[0].FilePath)}

func _popup_spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	var stage: Dictionary=runtime.next_stage()
	var active: bool=not runtime.state.active.is_empty() and runtime.now()<int(runtime.state.active.expires)
	spec["Btn_Close"]={"activate":Callable(self,"_popup_pressed")}
	spec["Nd_Bg/Label_Title"]={"role":"source_text","text":"%s 승급 심사" % str(stage.get("name",""))}
	spec["Nd_Common/Btn_Quest"]={"visible":not active,"activate":Callable(self,"_start_trial")}
	spec["Nd_Common/Btn_Challenge"]={"visible":active,"activate":Callable(self,"_review").bind("quest")}
	for state: String in ["Normal","Disabled"]:
		spec["Btn_Challenge/%s/Label" % state]={"role":"source_text","text":str(CHALLENGE_TEXT[2]).replace("{0}",str(_used_today(runtime))).replace("{1}",str(int(runtime.source.daily_limit)))}
	spec["Nd_Donation/Btn_Donation"]={"activate":Callable(self,"_review").bind("donation")}
	return spec

static func _used_today(runtime: Object) -> int:
	return int(runtime.state.attempts) if int(runtime.state.day)==runtime.day(runtime.now()) else 0

func _stage() -> Dictionary:
	_drop_popup()
	# After the last stage there is nothing left to be promoted to.
	if _popup and _runtime().next_stage().is_empty():_popup=false
	var result: Dictionary=super._stage()
	if result.get("ok",false) and _popup:
		var opened: Dictionary=_open_popup()
		if not opened.get("ok",false):return opened
		result.filled.popup=true
		result.filled.popup_rows=opened
	return result

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var stages: Array=runtime.source.stages
	var achieved: int=runtime.state.achieved.size()
	var geometry: Dictionary=_row_geometry(BADGE)
	var badges: Dictionary=_virtual_list(root,out,"Nd_Badge/ListView",range(stages.size()),geometry.size,_badge_row.bind(geometry.origin))
	if not badges.get("ok",false):return badges
	var benefits: Array=[]
	var totals: Dictionary=runtime.totals()
	for kind: String in totals:
		benefits.append({"member":BENEFIT,"spec":{"Panel/Label_Main":{"role":"source_text","text":"%s %s" % [runtime.effect_label(kind),_signed(float(totals[kind]))]},"Panel/Label_Sub":{"visible":false}}})
	if benefits.is_empty():benefits.append({"member":BENEFIT,"spec":{"Panel/Label_Main":{"role":"source_text","text":"아직 달성한 작위가 없습니다."},"Panel/Label_Sub":{"visible":false}}})
	var listed: Dictionary=_fill_list(root,out,"Nd_Benefit/ListView",benefits)
	if not listed.get("ok",false):return listed
	var status: Array=[]
	var lines: Array[String]=_main_lines(runtime)
	for index: int in lines.size():
		# The title's benefits are grey until it is achieved, as its name is.
		var on: bool=achieved>0 or index>=_current_stage(runtime).main_effects.size()
		status.append({"member":TEXT,"spec":{"Panel/Label":{"role":"source_text","text":lines[index],"visible":on},"Panel/Label_Disabled":{"role":"source_text","text":lines[index],"visible":not on}}})
	var symbol: Dictionary=_fill_list(root,out,"Nd_Symbol/ListView",status)
	if not symbol.get("ok",false):return symbol
	return {"ok":true,"stages":stages.size(),"achieved":achieved,"benefits":totals.size(),"status":status.size(),"flags":_show_flags(root,out,runtime),"popup":false,"popup_rows":{}}

## One stage row of the virtual list.
func _badge_row(index: int, key: String, origin: Vector2) -> Dictionary:
	var runtime: Object=_runtime()
	var stage: Dictionary=runtime.source.stages[index]
	var achieved: int=runtime.state.achieved.size()
	var done: bool=index<achieved
	var lines: Array[String]=_stage_lines(runtime,stage)
	var tables: bool=not SOURCE.not_installed()
	var grade: int=int(SOURCE.row("MainTitle",int(stage.get("main",0))).get("GradeID",1)) if tables else 1
	var spec: Dictionary={"Panel/Btn_Sub":{"activate":Callable(self,"_stage_pressed").bind(index)},
		"Btn_Sub/Normal":{"visible":done or index==achieved},"Btn_Sub/Disabled":{"visible":not done and index!=achieved},
		"Normal/Label_Title":{"role":"source_text","text":str(stage.get("name",""))},
		"Nd_Badge/Sp_Disabled":{"visible":not done}}
	for at: int in GRADES.size():spec["Nd_Bg/"+GRADES[at]]={"visible":true} if at==grade-1 else {"exclude":true}
	for line: int in range(4):
		spec["ListView/Panel_%d" % (line+1)]={"visible":line<lines.size()}
		spec["Panel_%d/Label" % (line+1)]={"role":"source_text","text":lines[line] if line<lines.size() else ""}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(BADGE,spec,out,key)
	if not built.get("ok",false):return built
	var picture: bool=tables and _picture(built.scene,out,"Nd_Badge/Sp_Icon",int(SOURCE.row("SubTitle",int(stage.get("id",0))).get("BadgeIconID",0)))
	return {"ok":true,"scene":built.scene,"origin":origin,"slots":1,"pictures":int(picture)}

func _picture(root: Node2D, out: Dictionary, suffix: String, asset: int) -> bool:
	var located: Dictionary=_locate(root,out,suffix)
	return located.get("ok",false) and _show_picture(located.player,located.offset,Images.resolve_asset(asset))

## The current title's flag in front, the next titles' behind it, at rest after
## Fx_Down. Returns the flags shown.
func _show_flags(root: Node2D, out: Dictionary, runtime: Object) -> int:
	if SOURCE.not_installed():return 0
	var mains: Array[int]=[]
	for stage: Dictionary in runtime.source.stages:
		if int(stage.main) not in mains:mains.append(int(stage.main))
	var first: int=mains.find(int(_current_stage(runtime).main))
	var shown: int=0
	for index: int in FLAGS.size():
		if first+index<mains.size() and _picture(root,out,"Title_List_Symbol/Nd_Symbol/"+FLAGS[index],int(SOURCE.row("MainTitle",mains[first+index]).get("SymbolID",0))):shown+=1
	var flags: Dictionary=_locate(root,out,"Title_List_Symbol/Nd_Symbol")
	if flags.get("ok",false):flags.player.seek_frame(80.0)
	return shown

func _open_popup() -> Dictionary:
	var runtime: Object=_runtime()
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	_popup_out={}
	_popup_shown=_popup_spec(runtime)
	var built: Dictionary=_scene_of(POPUP,_popup_shown,_popup_out)
	var filled: Dictionary=built
	if built.get("ok",false):
		_popup_scene=built.scene
		filled=_fill_popup(_popup_scene,_popup_out,runtime)
	_stage_trees=trees
	if not filled.get("ok",false):
		if built.get("ok",false):built.scene.free()
		_popup_scene=null
		_popup=false
		return filled
	# Over every stage row (each row's z follows its index).
	_popup_scene.z_index=POPUP_Z
	_scene.add_child(_popup_scene)
	_watch_popup_press()
	return filled

## The popup's Btn_Close fills the screen behind its two boxes: it keeps where
## the finger went down, and a finger that drags scrolls the list under it.
func _watch_popup_press() -> void:
	_press_at=Vector2.INF
	var close: Dictionary=_locate(_popup_scene,_popup_out,"Btn_Close")
	if not close.get("ok",false):return
	var button: Node=close.player.source_nodes[close.offset].get_meta("source_button")
	Router.close_behind_lists(button,_popup_scene)
	var lists: Callable=button.get_meta(Router.DRAG_META)
	button.set_meta(Router.DRAG_META,func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:_press_at=event.position
		lists.call(event))

## A press on a quest's row chooses it, one elsewhere in the two boxes does
## nothing, one beside them closes the popup.
func _popup_pressed() -> Dictionary:
	var at: Vector2=_press_at
	_press_at=Vector2.INF
	if at.is_finite() and is_instance_valid(_popup_scene):
		for index: int in _quest_rows.size():
			if _under(_quest_rows[index].scene,_quest_rows[index].out,"Panel",at):return _select_quest(int(_quest_rows[index].id))
		for box: String in ["Nd_Common/Bg_2","Nd_Donation/Bg_2"]:
			if _under(_popup_scene,_popup_out,box,at):return {"ok":true,"handled":true,"inside":box}
	return _close_popup()

func _under(root: Node2D, out: Dictionary, suffix: String, at: Vector2) -> bool:
	var located: Dictionary=_locate(root,out,suffix)
	var node: Node2D=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not is_instance_valid(node) or not node.is_visible_in_tree():return false
	var content: Node2D=node.get_node("SourceContentOrigin")
	var size: Vector2=_node_size(out,suffix)
	return Rect2(0.0,-size.y,size.x,size.y).has_point(content.get_global_transform_with_canvas().affine_inverse()*at)

func _drop_popup() -> void:
	if is_instance_valid(_popup_scene) and not _popup_scene.is_queued_for_deletion():
		_popup_scene.hide()
		_popup_scene.queue_free()
	_popup_scene=null
	_quest_rows.clear()
	for key: String in _scrolls.keys():
		if key.begins_with("/Nd_Common") or key.begins_with("/Nd_Donation"):_scrolls.erase(key)

func _quest_specs(runtime: Object) -> Array[Dictionary]:
	var stage: Dictionary=runtime.next_stage()
	var active: Dictionary=runtime.state.active if runtime.state.active is Dictionary else {}
	var rows: Array[Dictionary]=[]
	var quests: Array=stage.get("quests",[])
	if _quest not in quests and not quests.is_empty():_quest=int(active.get("quest",quests[0])) if not active.is_empty() else int(quests[0])
	var odds: float=float(runtime.policy.get("quest_success_percent",0.0))
	for raw: Variant in quests:
		var id: int=int(raw)
		var quest: Dictionary=runtime.source.quests.get(id,{})
		var access: String=runtime.trial_access(id,runtime.now())
		var running: bool=not active.is_empty() and int(active.get("quest",-1))==id
		var count: int=int(active.get("count",0)) if running else 0
		var hours: int=int(quest.get("limit_seconds",0))/3600
		var spec: Dictionary={"Panel/Nd_Normal":{"visible":access.is_empty()},"Panel/Nd_Disabled":{"visible":not access.is_empty()},"Panel/Nd_Complete":{"exclude":true},
			"Nd_Normal/Label_Time_R":{"visible":false},
			"Nd_CheckBox/Btn_Pressed":{"visible":id==_quest,"activate":Callable(self,"_select_quest").bind(id)},
			"Nd_CheckBox/Btn_Normal":{"visible":id!=_quest,"activate":Callable(self,"_select_quest").bind(id)},
			"Nd_Disabled/Label_Fail":{"visible":false}}
		var label: String="Label_100%" if odds>=100.0 else "Label_55%" if odds>=55.0 else "Label_20%"
		for name: String in ["Label_100%","Label_55%","Label_20%"]:
			spec["Nd_Probability/"+name]={"role":"source_text","text":_percent(odds),"visible":true} if name==label else {"exclude":true}
		for state: String in ["Nd_Normal","Nd_Disabled"]:
			spec[state+"/Label"]={"role":"source_text","text":str(quest.get("name",""))}
			spec[state+"/Label_Amount"]={"role":"source_text","text":"(%d/%d)%s" % [count,int(quest.get("amount",0))," · "+access if not access.is_empty() else ""]}
			spec[state+"/Label_Time"]={"role":"source_text","text":"%d시간" % hours}
		rows.append({"member":COMMON,"spec":spec,"id":id})
	return rows

static func _percent(value: float) -> String:
	return ("%d%%" % int(value)) if value==floorf(value) else String.num(value,2)+"%"

func _fill_popup(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var stage: Dictionary=runtime.next_stage()
	_quest_rows=_quest_specs(runtime)
	var common: Dictionary=_fill_list(root,out,"Nd_Common/ListView",_quest_rows)
	if not common.get("ok",false):return common
	for index: int in range(common.scenes.size()):
		_quest_rows[index].scene=common.scenes[index]
		_quest_rows[index].out=common.outs[index]
		for state: String in ["Nd_Normal","Nd_Disabled"]:_clear_clock(_locate(common.scenes[index],common.outs[index],state+"/Label_Time"))
	var cost: int=int(stage.get("cost",0))
	var have: int=runtime.powder_count()
	var donation: Array=[{"member":DONATION,"spec":{"Nd_CheckBox/Btn_Pressed":{"visible":true},"Nd_CheckBox/Btn_Normal":{"visible":false},
		"Panel/Label":{"role":"source_text","text":_powder_name(runtime)},
		"Panel/Label_Amount":{"role":"source_text","text":"%s/%s" % [_number(have),_number(cost)]}}}]
	var gift: Dictionary=_fill_list(root,out,"Nd_Donation/ListView",donation)
	if not gift.get("ok",false):return gift
	# The authored diamond is a sample of the donated currency's picture.
	var paid: Array=[] if SOURCE.not_installed() else SOURCE.related("SubTitleDonation","SubTitleID",int(stage.get("id",0)))
	var picture: bool=not paid.is_empty() and _picture(gift.scenes[0],gift.outs[0],"Panel/Sp_Icon",int(SOURCE.row("Currency",int(paid[0].CurrencyID)).get("AssetID",0)))
	return {"ok":true,"quests":_quest_rows.size(),"selected":_quest,"powder":have,"cost":cost,"picture":picture}

static func _powder_name(runtime: Object) -> String:
	return str(runtime.source.powder_record.get("source_display_name","상급 축복의 가루"))

## The clock is a child of the time label, left of its authored "00일". A
## wider "24시간" grows to the left (right anchor): the clock moves with it.
static func _clear_clock(located: Dictionary) -> void:
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not node is Node2D or not node.has_meta("source_text"):return
	var label: Node2D=node.get_meta("source_text")
	var over: float=minf(0.0,label.source_block().position.x)
	for child: Node in label.get_parent().get_children():
		if child!=label and child is Node2D:child.position.x+=over

static func _signed(value: float) -> String:
	return ("+" if value>0 else "")+(str(int(value)) if value==floorf(value) else String.num(value,2))

func _stage_lines(runtime: Object, stage: Dictionary) -> Array[String]:
	var lines: Array[String]=[]
	for id: Variant in stage.get("sub_effects",[]):
		var effect: Dictionary=runtime.source.effects.get(int(id),{})
		if not effect.is_empty():lines.append(_effect_text(runtime,effect))
	return lines

func _effect_text(runtime: Object, effect: Dictionary) -> String:
	return "%s %s" % [runtime.effect_label(str(effect.get("type",""))),_signed(float(effect.get("value",0)))]

## The main title's own benefits, then the running trial.
func _main_lines(runtime: Object) -> Array[String]:
	var lines: Array[String]=[]
	for id: Variant in _current_stage(runtime).get("main_effects",[]):
		var effect: Dictionary=runtime.source.effects.get(int(id),{})
		if not effect.is_empty():lines.append(_effect_text(runtime,effect))
	if not runtime.state.active.is_empty():
		var quest: Dictionary=runtime.source.quests.get(int(runtime.state.active.quest),{})
		lines.append("%s %d/%d" % [str(quest.get("name","")),int(runtime.state.active.count),int(quest.get("amount",0))])
	elif not runtime.next_stage().is_empty():
		# TWILIGHT's own line: 승급 심사 도전 (n/10) shows the day's tries only
		# once a quest is accepted, which is too late to plan by.
		lines.append("오늘 일반 심사 %d / %d" % [_used_today(runtime),int(runtime.source.daily_limit)])
	return lines

func _stage_pressed(index: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _popup:return _close_popup()
	var runtime: Object=_runtime()
	var achieved: int=runtime.state.achieved.size()
	if index<achieved:
		_message("%s 달성" % str(runtime.source.stages[index].name))
		return {"ok":true,"achieved":true}
	if index>achieved:
		_message(str(LOCKED_TEXT[2]))
		return {"ok":false,"code":"title_stage_locked"}
	_popup=true
	var opened: Dictionary=_open_popup()
	return {"ok":true,"handled":true,"popup_rows":opened} if opened.get("ok",false) else opened

func _close_popup() -> Dictionary:
	_popup=false
	_drop_popup()
	return {"ok":true,"handled":true}

func _select_quest(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	_quest=id
	var rows: Array[Dictionary]=_quest_specs(_runtime())
	if rows.size()!=_quest_rows.size():return _stage()
	for index: int in rows.size():
		var held: Dictionary=_quest_rows[index]
		if not _same_unbound(held.spec,rows[index].spec) or not _apply_changed_bindings(held.scene,held.out,held.spec,rows[index].spec):return _stage()
		held.spec=rows[index].spec
	return {"ok":true,"handled":true,"selected":id}

func _start_trial() -> Dictionary:
	var runtime: Object=_runtime()
	var result: Dictionary=runtime.start_trial(_quest,int(runtime.state.revision))
	if not str(result.get("message","")).is_empty():_message(str(result.message))
	_stage()
	return result

## What a try spends, its real odds and what a failure costs, then the
## existing attempt after confirmation.
func _review_text(runtime: Object, stage: Dictionary, route: String) -> String:
	var ask: String=str(ASK_TEXT[2])
	if route=="donation":
		return "%s\n%s %s개 · 성공 확률 %s\n실패해도 기부한 재료는 사라집니다." % [ask,_powder_name(runtime),_number(int(stage.cost)),
			_percent(float(stage.probability_raw)*100.0/float(runtime.policy.donation_denominator))]
	return "%s\n성공 확률 %s\n실패하면 퀘스트를 다시 수행해야 합니다." % [ask,_percent(float(runtime.policy.quest_success_percent))]

func _review(route: String) -> Dictionary:
	var runtime: Object=_runtime()
	var revision: int=int(runtime.state.revision)
	var reviewed: Dictionary=runtime.review(route,revision)
	if not reviewed.get("ok",false):
		_message(str(reviewed.get("message","")))
		return reviewed
	var owner: Object=hud()
	var stage: Dictionary=runtime.next_stage()
	FeatureReview.request(owner,"작위 승급 심사",_review_text(runtime,stage,route),"심사",func(_count: int) -> void:
		var result: Dictionary=runtime.attempt(route,revision)
		if is_open():_stage()
		if result.get("ok",false) and _show_result(runtime,stage):return
		if not str(result.get("message","")).is_empty():_message(str(result.message)))
	return {"ok":true,"review":route}

func _show_result(runtime: Object, stage: Dictionary) -> bool:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if not is_open() or not parent is Node:return false
	# One screen per result: its record is shaped for the stage, and the renderer
	# keeps a pack's scene records.
	close_probability()
	_result_screen=ResultScreen.new()
	if not _result_screen.configure(_pack,hud()).get("ok",false):return false
	var success: bool=bool(runtime.state.last_result.get("success",false))
	var text: Dictionary=ResultScreen.sentences(runtime.source,stage,success,int(runtime.state.revision),str(world().get("character_display_name")))
	if not _result_screen.open(parent,success,text,str(stage.get("name","")),_stage_lines(runtime,stage),ResultScreen.pictures(stage)).get("ok",false):return false
	_result_screen.cover(_scene)
	return true

## The result screen while it is open (it owns every press), else null: the HUD
## and the back key treat it as the 확률 popups of the other windows.
func probability_scene() -> Node2D:
	return _result_screen._scene if _result_screen!=null and _result_screen.is_open() else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_result_screen.close()
	return true

func close() -> void:
	close_probability()
	_drop_popup()
	super.close()

## A press beside the popup closes it; nothing under it opens.
func _help() -> Dictionary:
	if _popup:return _close_popup()
	return {"ok":true,"original_help":_open_help(HelpBox.TITLE).get("handled",false)}

func _close_requested() -> Dictionary:
	return _close_popup() if _popup else super._close_requested()

func skippable() -> bool:
	return _result_screen!=null and _result_screen.skippable()

func skip_presentation() -> bool:
	return _result_screen.skip_presentation()

func presentation_scene() -> Variant:
	return _result_screen._scene if _result_screen!=null else null
