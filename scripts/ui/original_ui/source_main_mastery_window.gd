extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 무기 숙련 window: Mastery_All (frame, title, close) with
## the weapon list (Mastery_List_Weapon rows: the weapon's own original icon
## through MasteryWeaponType.AssetID, the equipped mark, Lv n/max), the
## selected weapon's info (type, Lv, progress to the next level), the option
## rows (Mastery_List_Option per owned level: Lv, the four field colours from
## the original MasteryGradeView.ColorID -> Color -> ColorTable values, option
## 1 / option 2 names and values, the four field locks, the colour matching
## bonus (Mastery_List_Bonus) and the 레벨 부족 notice), the colour odds of
## Mastery_DetailInfo (MasteryGradeView.Probability), the in-window help
## (Mastery_Help, Btn_HelpBox / Btn_Back) and the actions 옵션 획득 (acquire),
## 변경 하기 by ticket (Btn_Change01) or by currency (Btn_Change02) and
## 숙련치 획득 (purchase).
## Every quote, payment, roll and save is the existing world.weapon_mastery
## runtime (quote -> HUD confirmation -> execute, set_color_lock). A weapon
## with partially owned (legacy) levels opens the existing mastery panel,
## which keeps 부분 옵션 복구.
## A press on a level's options shows that level's possible values with their
## odds (Nd_Option/Nd_List01, Nd_List02: MasteryBonusView by Slot), a press on
## its bonus cell the bonus of each colour (Nd_MatchingBonus:
## MasteryGradeMatchingBonus, named by MasteryGradeView.DescID). Their row
## members, and Bt_Compose_Touch, are read from the installed complete UI
## manifest; without it both boxes stay out and a roll shows its result at once.
## A committed 옵션 획득 / 변경 하기 plays the row's own roulette
## (source_mastery_roulette.gd); the result is saved before it starts.
## A press updates the changed nodes of the open window; nothing is rebuilt.
## Left empty: the level arrows (one step only), Nd_Weapon and an icon whose
## original picture is not in the image pack.
## The weapon row's gauge ring (Mastery_List_Weapon ProgressBg / ProgressBar,
## Com_Skillful_Gauge of Atlas_Common2 around the weapon icon) fills with the
## weapon's progress to its next level: the original ProgressBar picture,
## revealed clockwise from the top by a radial shader (source_radial_fill;
## TWILIGHT 근사 of the client's radial ProgressTimer, whose start and
## direction are not in the CSB).
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const RadialFill=preload("res://scripts/ui/original_ui/source_radial_fill.gd")
const ROOT="UI/Mastery/Mastery_All.csb"
const WEAPON_ROW="UI/Mastery/Mastery_List_Weapon.csb"
const OPTION_ROW="UI/Mastery/Mastery_List_Option.csb"
const Extended=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
## Loaded by the first roll.
const ROULETTE_SCRIPT="res://scripts/ui/original_ui/source_mastery_roulette.gd"
const SKIP="UI/Mastery/Bt_Compose_Touch.csb"
const OPTION_TEXT="UI/Mastery/Mastery_Text_Option.csb"
const MATCHING_TEXT="UI/Mastery/Mastery_Text_MatchingBonus.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	OPTION_TEXT:[125597023,5495,"31003311fd81e4fc3b35c6813adf58253468a3167447408721b46a91b9237483"],
	MATCHING_TEXT:[125591483,5502,"5bcd0507c5b75d4ec8f913bb73b1eef51a6b7f8ac008e161e601e28be634459a"],
	SKIP:[123550796,17940,"8cffe3d67690c6319ffd29c59525e9586a398adeb5b24dab572831d6cfdcce82"],
}
## [original table, ID, its sentence]: the sentence is used as written, so the
## first opening does not read two whole text tables (87 ms).
const OPTION_TITLE: Array=["UITextData_Korean",54223,"숙련 옵션{0}"]
const MATCHING_TITLE: Array=["UIErrorTextData_Korean",21604,"색상 매칭 보너스"]
const MATCHING_TIP: Array=["UIErrorTextData_Korean",21634,"동일한 슬롯 색 매칭 시 해당 옵션을 획득합니다."]
## MasteryGradeView.DescID 1104722 .. 1104752 (DescData_Korean).
const GRADE_NAMES: Dictionary={2:"그린 매칭",3:"블루 매칭",4:"레드 매칭",5:"퍼플 매칭"}
const OPTIONS="ListView_Option"
const VALUE_LISTS: Dictionary={1:"Nd_Option/Nd_List01/ListView",2:"Nd_Option/Nd_List02/ListView"}
const BONUS_TEXT="Mastery_List_Bonus/Panel_1/Label_Matching_Bonus"
const MATCHING_LIST="Nd_MatchingBonus/Nd_List01/ListView"
const COST_NODES: Array[String]=["Btn_Change01/Normal/","Btn_Change01/Disabled/Nd_Info/","Btn_Change02/Normal/","Btn_Mastery_Get/Normal/Nd_Cost/","Btn_Mastery_Get/Disabled/Nd_Cost/"]
## The four colour fields of a level: option 1 name / value, option 2 name / value.
const FIELDS: Array[Array]=[["Label_Stat",1,"name"],["Label_Stat_Num",1,"value"],["Label_Symbol_Name",2,"name"],["Label_Symbol_Num",2,"value"]]
const ROULETTE: Array[String]=["Panel_Text_Stat","Panel_Text_Stat_Num","Panel_Text_Stat_Symbol","Panel_Text_Stat_Symbol_Num","Fx_Roulette_Start_01","Fx_Roulette_Start_02","Fx_Roulette_Start_03","Fx_Roulette_Start_04","Fx_Roulette__End01_Stat","Fx_Roulette__End01_Stat_Num","Fx_Roulette__End01_Symbol","Fx_Roulette__End01_Symbol_Num","Fx_Roulette__End02_Stat","Fx_Roulette__End02_Stat_Num","Fx_Roulette__End02_Symbol","Fx_Roulette__End02_Symbol_Num"]
var selected: int=0
var help: bool=false
## The level whose values the detail panel shows, and whether it shows the
## colour matching bonuses instead.
var picked: int=1
var matching: bool=false
var _extra: RefCounted
var _extra_read: bool=false
var _shown: Dictionary={}
## List suffix -> {key, content, size, gap, rows:[{scene, out, spec, colors, member}]}
var _lists: Dictionary={}
var _weapons: Array[Dictionary]=[]
var _cost_icons: Dictionary={}
var _roll: RefCounted
var _marked: Variant=null
## The state changed while the roulette ran: shown when it ends.
var _stale: bool=false

func required_members() -> Array[String]:
	return [ROOT,WEAPON_ROW,OPTION_ROW]

func _root_member() -> String:
	return ROOT

func _pack_for(member: String) -> RefCounted:
	return _extra if _extra!=null and SPANS.has(member) else _pack

## The kit reads the authored records only; no row writes into them.
func _share_stage_records() -> bool:
	return true

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("weapon_mastery") if owner!=null else null

func open(parent: Node) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not runtime.enabled or not str(runtime.balance_error).is_empty() or runtime.core.levels.is_empty():return _fail("source_mastery_window_runtime_unavailable")
	help=false
	matching=false
	if not _extra_read:
		_extra_read=true
		_extra=Extended.over(_pack,SPANS)
	var equipped: int=_equipped(runtime)
	if runtime.core.levels.has(equipped):selected=equipped
	elif not runtime.core.levels.has(selected):selected=int(runtime.core.levels.keys()[0])
	if _partial(runtime,selected):return _native()
	picked=_first_level(runtime)
	return open_window(parent)

## 옵션 획득's level while there is one, else the weapon's first.
func _first_level(runtime: Object) -> int:
	return maxi(1,claimable_level(runtime,selected))

static func _partial(runtime: Object, weapon: int) -> bool:
	return not (runtime.core.partial_status(runtime.state,weapon).get("frozen",[]) as Array).is_empty()

## Original slot colour [r, g, b] of a MasteryGradeView grade
## (ColorID -> Color.ColorTableID -> ColorTable.Value); [] without one.
static func grade_color(runtime: Object, grade: int) -> Array:
	for row: Dictionary in runtime.core.tables.get("MasteryGradeView",[]):
		if int(row.GradeID)!=grade:continue
		var color: Dictionary=SOURCE.row("Color",int(row.get("ColorID",0)))
		var value: String=str(SOURCE.row("ColorTable",int(color.get("ColorTableID",0))).get("Value","")).trim_prefix("#")
		if value.length()==6 and Color.html_is_valid("#"+value):
			var parsed:=Color.html("#"+value)
			return [parsed.r8,parsed.g8,parsed.b8]
	return []

func _equipped(runtime: Object) -> int:
	var owner: Object=world()
	if owner==null or not owner.has_method("_mastery_actual_weapon_type"):return 0
	return int(runtime.core.normalize_weapon(int(owner.call("_mastery_actual_weapon_type"))))

static func _max_level(runtime: Object, weapon: int) -> int:
	var top: int=0
	for row: Dictionary in runtime.core.levels.get(weapon,[]):top=maxi(top,int(row.Level))
	return top

static func _progress(runtime: Object, weapon: int, points: String, level: int) -> float:
	var low: float=0.0
	var high: float=-1.0
	for row: Dictionary in runtime.core.levels.get(weapon,[]):
		if int(row.Level)==level:low=float(row.CumulativePoint)
		if int(row.Level)==level+1:high=float(row.CumulativePoint)
	if high<0.0:return 100.0
	return clampf(100.0*(float(points)-low)/maxf(1.0,high-low),0.0,100.0)

## The first reached level without options (옵션 획득), else 0.
static func claimable_level(runtime: Object, weapon: int) -> int:
	var entry: Dictionary=runtime.core.record(runtime.state,weapon)
	for level: int in range(1,runtime.core.achieved_level(weapon,str(entry.points))+1):
		if runtime.core.acquire_availability(runtime.state,weapon,level,{}).get("ok",false):return level
	return 0

func _spec() -> Dictionary:
	_shown=_window_spec()
	return _shown

func _window_spec() -> Dictionary:
	var runtime: Object=_runtime()
	var spec: Dictionary={}
	_cost_icons={}
	for name: String in ["Nd_Level/Btn_Left","Nd_Level/Btn_Right","Nd_Fx_Mastery_List","Nd_SkillFull_Option/Nd_Weapon"]:spec[name]={"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	var entry: Dictionary=runtime.core.record(runtime.state,selected)
	var level: int=runtime.core.achieved_level(selected,str(entry.points))
	spec["Panel_Weapon_Info/Nd_Info/Label_Type"]={"role":"source_text","text":runtime.weapon_name(selected)}
	spec["Panel_Weapon_Info/Nd_Info/Label_Level_Num"]={"role":"source_text","text":"%d/%d" % [level,_max_level(runtime,selected)]}
	spec["Panel_Weapon_Info/Nd_Info/Label_Per"]={"role":"source_text","text":"( %s%% )" % String.num(_progress(runtime,selected,str(entry.points),level),3).pad_decimals(3)}
	# Mastery_DetailInfo: the colour odds (MasteryGradeView.Probability, 1,000,000 = 100%).
	for pair: Array in [[2,"Label_Green"],[3,"Label_Blue"],[4,"Label_Red"],[5,"Label_Purple"]]:
		var odds: float=0.0
		for row: Dictionary in runtime.core.tables.get("MasteryGradeView",[]):
			if int(row.GradeID)==int(pair[0]):odds=float(row.get("Probability",0))/10000.0
		spec["Nd_List_Color/"+str(pair[1])]={"role":"source_text","text":"%s %s%%" % [runtime.grade_name(int(pair[0])),String.num(odds,1)]}
	spec["Mastery_DetailInfo/Nd_Title/Label_Title"]={"role":"source_text","text":runtime.weapon_name(selected)}
	if _extra==null:
		for name: String in ["Nd_Option/Nd_List01","Nd_Option/Nd_List02","Nd_MatchingBonus"]:spec[name]={"exclude":true}
	else:
		for slot: int in [1,2]:spec["Nd_Option/Nd_List0%d/Label_Title" % slot]={"role":"source_text","text":str(OPTION_TITLE[2]).replace("{0}",str(slot))}
		spec["Nd_MatchingBonus/Nd_List01/Label_Title"]={"role":"source_text","text":str(MATCHING_TITLE[2])}
		spec["Nd_SkillFull_Option/Nd_MatchingBonus"]={"visible":not help and matching}
	# The in-window help over the detail panel (Btn_HelpBox / Btn_Back).
	spec["Mastery_Help"]={"visible":help}
	for name: String in ["Mastery_DetailInfo/Img_Bg","Nd_SkillFull_Option/Img_Gra_Top","Nd_SkillFull_Option/Sp_Deco","Mastery_DetailInfo/Nd_Title"]:spec[name]={"visible":not help}
	spec["Nd_SkillFull_Option/Label_Tip"]={"role":"source_text","text":str(MATCHING_TIP[2]),"visible":not help}
	spec["Nd_SkillFull_Option/Nd_Option"]={"visible":not help and not matching}
	spec["Nd_SkillFull_Option/Btn_HelpBox"]={"visible":not help,"activate":Callable(self,"_help").bind(true)}
	spec["Nd_SkillFull_Option/Btn_Back"]={"visible":help,"activate":Callable(self,"_help").bind(false)}
	# Actions: 옵션 획득 replaces the two 변경 하기 buttons while a reached level has no options.
	var claim: int=claimable_level(runtime,selected)
	_action(spec,"Btn_OptionGet",runtime.quote("acquire",selected,0,claim) if claim>0 else {},"acquire","currency",claim>0)
	_action(spec,"Btn_Change01",runtime.quote("reset",selected,0,0,"ticket"),"reset","ticket",claim==0)
	_action(spec,"Btn_Change02",runtime.quote("reset",selected,0,0,"currency"),"reset","currency",claim==0)
	_action(spec,"Btn_Mastery_Get",runtime.quote("purchase",selected),"purchase","currency",true)
	var used: int=int(runtime.core.purchase_usage(runtime.state,runtime.purchase_period()).get("count",0))
	var limit: int=(runtime.core.tables.get("MasteryPointPayment",[]) as Array).size()
	for state: String in ["Normal","Disabled"]:spec["Btn_Mastery_Get/%s/Label" % state]={"role":"source_text","text":"숙련치 획득 (%d/%d)" % [used,limit]}
	return spec

## One action button: Normal / Disabled by the runtime quote, the quoted cost
## (its currency's own picture: _show_costs) and the confirmation.
func _action(spec: Dictionary, button: String, quote: Dictionary, action: String, payment: String, shown: bool) -> void:
	var ok: bool=bool(quote.get("ok",false))
	var charge: Dictionary=quote.get("charge",{})
	spec[button]={"visible":shown,"activate":Callable(self,"_press").bind(action,payment)}
	for cost_node: String in COST_NODES:
		if not cost_node.begins_with(button):continue
		_cost_icons[cost_node]=int(charge.get("CurrencyID",0))
		spec[cost_node+"Label_Amount"]={"role":"source_text","text":_number(int(charge.get("Cost",0))),"visible":not charge.is_empty()}
		spec[cost_node+"Bg_Amount"]={"visible":not charge.is_empty()}
	spec[button+"/Normal"]={"visible":ok}
	spec[button+"/Disabled"]={"visible":not ok}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	_lists.clear()
	_weapons=_weapon_rows(runtime)
	var listed: Dictionary=_fill_list(root,out,"Nd_Weapon_List/ListView_List",_weapons,NAN,true)
	if not listed.get("ok",false):return listed
	var icons: int=0
	var gauges: int=0
	for index: int in _weapons.size():
		var row: Dictionary=_weapons[index]
		row.scene=listed.scenes[index]
		row.out=listed.outs[index]
		var located: Dictionary=_locate(row.scene,row.out,"Nd_Contents/Icn_Type")
		if located.get("ok",false) and _show_picture(located.player,located.offset,weapon_icon(runtime,row.weapon)):icons+=1
		if _fill_gauge(row.scene,row.out,row.gauge):gauges+=1
	var problem: Dictionary=_fill_rows(root,out,runtime)
	if not problem.is_empty():return problem
	_show_costs(root,out)
	return {"ok":true,"selected":selected,"weapons":_weapons.size(),"icons":icons,"gauges":gauges,"option_rows":_lists[OPTIONS].rows.size(),"help":help,"details":_extra!=null}

func _weapon_rows(runtime: Object) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var equipped: int=_equipped(runtime)
	for key: Variant in runtime.core.levels:
		var weapon: int=int(key)
		var entry: Dictionary=runtime.core.record(runtime.state,weapon)
		var on: bool=weapon==selected
		rows.append({"member":WEAPON_ROW,"weapon":weapon,"gauge":gauge_ratio(runtime,weapon),"spec":{"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select").bind(weapon)},
			"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_select").bind(weapon)},
			"Nd_Contents/Sp_Equip":{"visible":weapon==equipped},"Nd_Contents/Sp_New":{"visible":false},
			"Nd_Contents/Icn_Type":{"role":"source_asset_slot","visible":false},"Nd_Contents/ProgressBar":{"visible":true},
			"Nd_Contents/Label_Level_Num":{"role":"source_text","text":"%d/%d" % [runtime.core.achieved_level(weapon,str(entry.points)),_max_level(runtime,weapon)]},
			"Panel/Btn_Disabled":{"exclude":true},"Panel/Fx_Start":{"exclude":true}}})
	return rows

## The option rows and, with their row members, the detail lists. {} when done.
func _fill_rows(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var wanted: Dictionary={OPTIONS:_option_rows(runtime)}
	if _extra!=null:
		for slot: int in VALUE_LISTS:wanted[VALUE_LISTS[slot]]=_value_rows(runtime,slot)
		wanted[MATCHING_LIST]=_matching_rows(runtime)
	for suffix: String in wanted:
		var synced: Dictionary=_sync_rows(root,out,suffix,wanted[suffix])
		if not synced.get("ok",false):return synced
	_mark_picked()
	return {}

## The picked cell's own Fx_Select, whose last frame keeps the select picture.
func _mark_picked() -> void:
	if _extra==null:return
	for row: Dictionary in _lists[OPTIONS].rows:
		if row.level!=picked:continue
		var cell: Node2D=row.scene
		if matching:
			var bonus: Dictionary=_locate(row.scene,row.out,"Mastery_List_Bonus/Panel_1")
			if not bonus.get("ok",false):return
			cell=bonus.player
		if _marked==cell:return
		_marked=cell
		cell.play("Fx_Select")
		return
	_marked=null

## The values a level's option can take in `slot`, with their odds
## (MasteryBonusView.Probability, 1,000,000 = 100%), the smallest first.
func _value_rows(runtime: Object, slot: int) -> Array:
	var found: Array=[]
	for group: int in runtime.core.options:
		var row: Dictionary=runtime.core.options[group].get(selected,{})
		if int(row.get("level",0))==picked and int(row.Slot)==slot:found.append(row)
	found.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(runtime.core.bonuses[int(a.BonusID)].Value)<int(runtime.core.bonuses[int(b.BonusID)].Value))
	return found.map(func(row: Dictionary) -> Dictionary:return {"member":OPTION_TEXT,"spec":{
		"Panel/Label_Option":{"role":"source_text","text":runtime.bonus_text(runtime.core.bonuses[int(row.BonusID)])},
		"Panel/Label_Num":{"role":"source_text","text":odds_text(int(row.Probability))}}})

## 970000 -> "97%", 3000 -> "0.3%".
static func odds_text(probability: int) -> String:
	return String.num(float(probability)/10000.0,4)+"%" if probability%10000!=0 else "%d%%" % (probability/10000)

## The bonus of four equal fields, per colour.
func _matching_rows(runtime: Object) -> Array:
	var rows: Array=[]
	for grade: Dictionary in runtime.core.tables.get("MasteryGradeView",[]):
		var id: int=int(grade.GradeID)
		var bonus: Dictionary=runtime.core.matching_bonus(selected,id)
		if bonus.is_empty():continue
		rows.append({"member":MATCHING_TEXT,"colors":{"Panel/Label_Matching":grade_color(runtime,id)},"spec":{
			"Panel/Label_Matching":{"role":"source_text","text":str(GRADE_NAMES.get(id,""))},
			"Panel/Label_Option":{"role":"source_text","text":runtime.bonus_text(bonus)}}})
	return rows

## Brings the vertical list at `suffix` to `rows` ([{member, spec, colors}]):
## a row that only differs in texts, visibility and colours keeps its nodes.
func _sync_rows(root: Node2D, out: Dictionary, suffix: String, rows: Array) -> Dictionary:
	if not _lists.has(suffix):
		var found: Dictionary=_list(root,out,suffix)
		if not found.get("ok",false):return found
		_lists[suffix]={"key":found.key,"content":found.content,"size":found.size,"gap":float(_node_options(out,suffix).get("itemMargin",0)),"rows":[],"used":0.0}
	var list: Dictionary=_lists[suffix]
	var at: float=list.size.y
	for index: int in rows.size():
		var row: Dictionary=rows[index]
		var geometry: Dictionary=_row_geometry(row.member)
		var held: Dictionary=list.rows[index] if index<list.rows.size() else {}
		if held.is_empty() or not _keep_row(held,row):
			var built: Dictionary=_build_row(list,row)
			if not built.get("ok",false):return built
			_place(list.content,built.scene,geometry,Vector2((list.size.x-geometry.size.x)*0.5,at-geometry.size.y))
			if held.is_empty():list.rows.append(built)
			else:
				list.rows[index]=built
				_free_row(held.scene)
		at-=geometry.size.y+list.gap
	while list.rows.size()>rows.size():_free_row(list.rows.pop_back().scene)
	var used: float=list.size.y-at-list.gap
	if used!=list.used or not _scrolls.has(list.key):
		list.used=used
		var value: float=float(_scrolls.get(list.key,{}).get("value",0.0))
		_scrolls[list.key]={"content":list.content,"min":minf(0.0,list.size.y-used),"value":0.0}
		_scroll_to(list.key,value)
	return {"ok":true}

func _build_row(list: Dictionary, row: Dictionary) -> Dictionary:
	var spec: Dictionary=row.spec
	var colors: Dictionary=row.get("colors",{})
	if not colors.is_empty():
		spec=spec.duplicate()
		for name: String in colors:
			if colors[name].is_empty():continue
			spec[name]=(spec.get(name,{}) as Dictionary).duplicate()
			spec[name].color=colors[name]
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(row.member,spec,row_out,list.key)
	if not built.get("ok",false):return built
	built.scene.set_meta(ROW_LIST_META,list.key)
	_forward_row_drags(built.scene,list.key)
	return {"ok":true,"scene":built.scene,"out":row_out,"spec":row.spec,"colors":colors,"member":row.member,"level":row.get("level",0)}

func _keep_row(held: Dictionary, row: Dictionary) -> bool:
	if held.member!=row.member or not _same_unbound(held.spec,row.spec) or not _apply_changed_bindings(held.scene,held.out,held.spec,row.spec):return false
	var colors: Dictionary=row.get("colors",{})
	for name: String in colors:
		if colors[name]!=held.colors.get(name,[]) and not _tint(_locate(held.scene,held.out,name),colors[name]):return false
	held.spec=row.spec
	held.colors=colors
	held.level=row.get("level",0)
	return true

## The colour of a mounted node (the "color" binding is read at build only).
static func _tint(located: Dictionary, rgb: Array) -> bool:
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if rgb.size()!=3 or not is_instance_valid(node) or not node.has_meta("source_rgba"):return false
	node.set_meta("source_rgba",rgb+[int(node.get_meta("source_rgba")[3])])
	located.player._sync_source_display(node,located.player._display_above(node,located.player._source_parent_display()),true)
	return true

static func _free_row(scene: Node2D) -> void:
	scene.hide()
	scene.queue_free()

## The picture of the currency each button takes (Currency.AssetID).
func _show_costs(root: Node2D, out: Dictionary, before: Dictionary={}) -> void:
	for node: String in _cost_icons:
		var currency: int=_cost_icons[node]
		if before.get(node,0)==currency:continue
		var located: Dictionary=_locate(root,out,node+"Icon")
		if not located.get("ok",false):continue
		if currency==0 or not _show_picture(located.player,located.offset,SourceImages.resolve_asset_value(_runtime().core.find_row("Currency",currency).get("AssetID"))):
			located.player.set_bound_visible(located.offset,false)

## A press or a result: only what changed is touched. The window is built again
## when a part cannot be changed in place.
func _update() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	var kept: bool=_update_in_place()
	_stage_trees=trees
	if not kept:return _stage()
	last_result={"ok":true,"handled":true,"member":_root_member(),"in_place":true,"filled":{"ok":true,"selected":selected,"weapons":_weapons.size(),"option_rows":_lists[OPTIONS].rows.size(),"help":help,"details":_extra!=null}}
	return last_result

func _update_in_place() -> bool:
	var runtime: Object=_runtime()
	var before: Dictionary=_shown
	var icons: Dictionary=_cost_icons.duplicate()
	var spec: Dictionary=_spec()
	if not _same_unbound(before,spec) or not _apply_changed_bindings(_scene,_out,before,spec):return false
	_show_costs(_scene,_out,icons)
	var weapons: Array[Dictionary]=_weapon_rows(runtime)
	if weapons.size()!=_weapons.size():return false
	for index: int in weapons.size():
		var held: Dictionary=_weapons[index]
		var row: Dictionary=weapons[index]
		if not _same_unbound(held.spec,row.spec) or not _apply_changed_bindings(held.scene,held.out,held.spec,row.spec):return false
		held.spec=row.spec
		if held.gauge!=row.gauge:_fill_gauge(held.scene,held.out,row.gauge)
		held.gauge=row.gauge
	return _fill_rows(_scene,_out,runtime).is_empty()

func _stage() -> Dictionary:
	_stale=false
	_finish_roll()
	return super._stage()

func refresh() -> Dictionary:
	if _roll!=null:
		_stale=true
		return {"ok":true,"handled":true,"rolling":true}
	return _update()

## 0..1: the weapon's mastery points between its current and next level
## (1 at the last level), the same figure as the info panel's ( n% ).
static func gauge_ratio(runtime: Object, weapon: int) -> float:
	var entry: Dictionary=runtime.core.record(runtime.state,weapon)
	var level: int=runtime.core.achieved_level(weapon,str(entry.points))
	return clampf(_progress(runtime,weapon,str(entry.points),level)/100.0,0.0,1.0)

## The row's original ProgressBar picture, shown up to `ratio` of the ring.
func _fill_gauge(scene: Node2D, out: Dictionary, ratio: float) -> bool:
	var located: Dictionary=_locate(scene,out,"Nd_Contents/ProgressBar")
	if not located.get("ok",false):return false
	var node: Variant=located.player.source_nodes.get(located.offset)
	var sprite: Variant=node.get_meta("source_sprite") if is_instance_valid(node) and node.has_meta("source_sprite") else null
	return sprite is Sprite2D and RadialFill.apply(sprite,ratio)

## The weapon's own original icon (MasteryWeaponType.AssetID of its base
## row); not ok (the slot stays empty) when the image pack lacks it.
static func weapon_icon(runtime: Object, weapon: int) -> Dictionary:
	for row: Dictionary in runtime.core.tables.get("MasteryWeaponType",[]):
		if int(row.BaseType)!=weapon or int(row.ActualType)!=weapon:continue
		return SourceImages.resolve_asset_value(row.get("AssetID"))
	return {"ok":false,"code":"source_mastery_weapon_type_missing"}

## The two options of a level as {Slot: {name, value}} (original Slot 1, 2).
static func level_options(runtime: Object, entry: Dictionary, weapon: int, level: int) -> Dictionary:
	var result: Dictionary={}
	var slots: Dictionary=runtime.core._owned_slots(entry,weapon,level)
	for slot: int in slots:
		var row: Dictionary=runtime.core.options[int(entry.options[int(slots[slot])].group_id)][weapon]
		result[slot]=split_bonus(runtime.bonus_text(runtime.core.bonuses[int(row.BonusID)]))
	return result

static func split_bonus(text: String) -> Dictionary:
	var cut: int=text.rfind(" +")
	return {"name":text.left(cut) if cut>0 else text,"value":text.substr(cut+1) if cut>0 else ""}

func _option_rows(runtime: Object) -> Array:
	var entry: Dictionary=runtime.core.record(runtime.state,selected)
	var reached: int=runtime.core.achieved_level(selected,str(entry.points))
	var owned: Array=[]
	for key: Variant in entry.colors:owned.append(int(key))
	owned.sort()
	var rows: Array=[]
	for level: int in owned:
		var colors: Array=entry.colors[str(level)]
		var locks: Array=entry.locks.get(str(level),[false,false,false,false])
		var texts: Dictionary=level_options(runtime,entry,selected,level)
		var on: bool=level==picked and _extra!=null
		var spec: Dictionary={"Nd_Level/Label_Level":{"role":"source_text","text":str(level)},"Nd_Level/Sp_New":{"visible":false},
			"Panel_1/Btn_Normal":{"visible":not (on and not matching),"activate":Callable(self,"_pick").bind(level,false)},
			"Panel_1/Btn_Pressed":{"visible":on and not matching},"Panel_1/Btn_Lock":{"exclude":true},
			"Panel_1/Fx_Line":{"exclude":true},"Panel_1/Fx_Mastery_List":{"exclude":true},"Panel_1/Fx_Panel":{"exclude":true},
			"Mastery_List_Bonus/Panel_1/Btn_Normal":{"visible":not (on and matching),"activate":Callable(self,"_pick").bind(level,true)},
			"Mastery_List_Bonus/Panel_1/Btn_Pressed":{"visible":on and matching}}
		for name: String in ["Panel_1/Nd_NotApply","Mastery_List_Bonus/Panel_1/Nd_NotApply"]:spec[name]={"visible":true} if level>reached else {"exclude":true}
		for name: String in ROULETTE:spec["Nd_Contents/"+name]={"exclude":true}
		var tints: Dictionary={}
		for field: int in range(4):
			var rgb: Array=grade_color(runtime,int(colors[field])) if field<colors.size() else []
			if not rgb.is_empty():tints["Nd_Bg/Img_Bg0%d" % (field+1)]=rgb
			var locked: bool=field<locks.size() and bool(locks[field])
			spec["Nd_Lock_Btn0%d/Btn_Lock" % (field+1)]={"visible":locked,"activate":Callable(self,"_lock").bind(level,field,false)}
			spec["Nd_Lock_Btn0%d/Btn_UnLock" % (field+1)]={"visible":not locked,"activate":Callable(self,"_lock").bind(level,field,true)}
			var text: Dictionary=texts.get(int(FIELDS[field][1]),{})
			spec["Nd_Contents/"+str(FIELDS[field][0])]={"role":"source_text","text":str(text.get(str(FIELDS[field][2]),"")),"visible":not text.is_empty()}
		# The colour matching bonus of four equal colours on a complete level.
		var same: bool=colors.size()==4 and texts.size()==2 and colors.all(func(c: Variant) -> bool: return int(c)==int(colors[0]))
		var bonus: Dictionary=runtime.core.matching_bonus(selected,int(colors[0])) if same else {}
		if _extra==null:spec["Panel_1/Mastery_List_Bonus"]={"visible":not bonus.is_empty()}
		spec[BONUS_TEXT]={"role":"source_text","text":runtime.bonus_text(bonus) if not bonus.is_empty() else ""}
		rows.append({"member":OPTION_ROW,"spec":spec,"colors":tints,"level":level,"locks":locks,"matched":int(colors[0]) if not bonus.is_empty() else 0})
	return rows

## --- Actions ------------------------------------------------------------------

func _select(weapon: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if weapon==selected:return {"ok":true,"same":true}
	selected=weapon
	if _partial(_runtime(),weapon):return _native()
	picked=_first_level(_runtime())
	for suffix: String in _lists:_scroll_to(_lists[suffix].key,0.0)
	return _update()

## A press on a level's options, or on its bonus cell.
func _pick(level: int, bonus: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _extra==null:return {"ok":true}
	picked=level
	matching=bonus
	# The lists are under the help while it is open.
	help=false
	return _update()

func _help(shown: bool) -> Dictionary:
	help=shown
	return _update()

func _lock(level: int, field: int, locked: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var result: Dictionary=_runtime().set_color_lock(selected,level,field,locked)
	_update()
	return result

func _press(action: String, payment: String) -> Dictionary:
	return _ask(action,claimable_level(_runtime(),selected) if action=="acquire" else 0,payment)

## The existing quote -> HUD confirmation -> execute of world.weapon_mastery.
func _ask(action: String, prefix: int, payment: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var runtime: Object=_runtime()
	var weapon: int=selected
	var quote: Dictionary=runtime.quote(action,weapon,0,prefix,payment)
	if not quote.get("ok",false):
		_message(runtime.reason_text(str(quote.get("reason","실패"))))
		return {"ok":false,"quoted":action,"reason":str(quote.get("reason",""))}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_mastery_window_confirmation_unavailable")
	var charge: Dictionary=quote.charge
	var title: String={"reset":"숙련 옵션 변경","acquire":"Lv.%d 숙련 옵션 획득" % prefix,"purchase":"숙련치 획득"}.get(action,action)
	var price: String="%s %s" % [runtime.currency_name(int(charge.CurrencyID)),_number(int(charge.Cost))]
	if action=="reset" and not (quote.get("frozen_levels",[]) as Array).is_empty():price+="\n일부만 보유한 레벨은 보존합니다"
	var run: Callable=func(_count: int) -> void:
		# Hits between quote and confirmation can grant points too. Compare
		# immediately around execute, never with the older review snapshot.
		var purchase: bool=action=="purchase" and is_open()
		var before: int=int(runtime.core.record(runtime.state,weapon).points) if purchase else 0
		var result: Dictionary=runtime.execute(action,weapon,0,prefix,quote.before,payment)
		var held: Array=_lists[OPTIONS].rows.duplicate() if _lists.has(OPTIONS) else []
		var old: Array=held.map(func(row: Dictionary) -> Dictionary:return row.duplicate())
		if is_open():
			if action=="acquire" and result.get("ok",false):
				picked=prefix
				matching=false
			_update()
		if not result.get("ok",false):
			_message(runtime.reason_text(str(result.get("reason","실패"))))
			return
		if purchase and is_open():
			var gained: int=int(runtime.core.record(runtime.state,weapon).points)-before
			if _point_result(runtime.weapon_name(weapon),gained):return
		if action!="purchase" and is_open() and weapon==selected and _start_roll(old,prefix):return
		_message(title+" 완료")
	# A free step has no price to confirm.
	if int(charge.Cost)==0 and action=="acquire":
		run.call(1)
		return {"ok":true,"quoted":action,"payment":payment,"confirmed":true}
	FeatureReview.request(owner,title,price,"실행",run)
	return {"ok":true,"quoted":action,"payment":payment}

## --- Roulette -----------------------------------------------------------------

## Plays the roll of the rows in view: `old` are the rows before it, `level`
## the acquired one (0: every owned level was changed).
func _start_roll(old: Array, level: int) -> bool:
	# The records the open window already read serve every row.
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	var started: bool=_roll_rows(old,level)
	_stage_trees=trees
	return started

func _roll_rows(old: Array, level: int) -> bool:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if _extra==null or not parent is Node:return false
	var runtime: Object=_runtime()
	var list: Dictionary=_lists[OPTIONS]
	var height: float=_row_geometry(OPTION_ROW).size.y
	if level>0:
		var before: float=0.0
		for row: Dictionary in list.rows:
			if row.spec["Nd_Level/Label_Level"].text==str(level):break
			before+=height+list.gap
		_scroll_to(list.key,-before)
	var rows: Array[Dictionary]=[]
	var wanted: Array=_option_rows(runtime)
	for index: int in list.rows.size():
		var row: Dictionary=wanted[index]
		if level>0 and row.level!=level:continue
		var top: float=(list.rows[index].scene as Node2D).position.y+float(_scrolls[list.key].value)+list.size.y
		if top<-height*0.5 or top>list.size.y+height*0.5:continue
		var fields: Array[int]=[]
		for field: int in 4:
			if not bool(row.locks[field]):fields.append(field)
		if fields.is_empty():continue
		var was: Dictionary=old[index] if index<old.size() else {}
		var values: Dictionary={}
		for slot: int in [1,2]:
			for name: String in ["name","value"]:values["%d%s" % [slot,name]]=[]
			for group: int in runtime.core.options:
				var option: Dictionary=runtime.core.options[group].get(selected,{})
				if int(option.get("level",0))!=row.level or int(option.Slot)!=slot:continue
				var text: Dictionary=split_bonus(runtime.bonus_text(runtime.core.bonuses[int(option.BonusID)]))
				for name: String in text:values["%d%s" % [slot,name]].append(text[name])
		rows.append({"spec":row.spec,"colors":was.get("colors",{}),"scene":list.rows[index].scene,"fields":fields,
			"old":was.get("spec",{}),"values":values,"matched":row.matched,"held":list.rows[index],"before":was,"after":row})
	if rows.is_empty():return false
	_roll=load(ROULETTE_SCRIPT).new()
	var started: bool=_roll.start(self,parent,list,rows,_finish_roll)
	if not started:_finish_roll()
	return started

func _finish_roll() -> void:
	if _roll==null:return
	var roll: RefCounted=_roll
	_roll=null
	roll.stop()
	if _stale:
		_stale=false
		_update()

## The roulette while it runs: it owns every press ("즉시 결과 확인"), and the
## HUD and the back key treat it as the 확률 popups of the other windows.
func probability_scene() -> Node2D:
	return _roll.touch if _roll!=null and is_instance_valid(_roll.touch) else null

func close_probability() -> bool:
	if _roll==null:return false
	_finish_roll()
	return true

func close() -> void:
	_stale=false
	_finish_roll()
	_lists.clear()
	_weapons.clear()
	super.close()

func _point_result(weapon: String, amount: int) -> bool:
	var owner: Object=hud()
	if not owner is Node or not owner.has_method("confirm_source_action"):return false
	var host: Node=owner.get_node_or_null("Root")
	var controller: Variant=owner.get("original_main_ui_controller")
	if host==null or host.has_node("TwilightConfirmation") or not is_instance_valid(controller):return false
	var popup:=preload("res://scripts/ui/original_ui/source_mastery_point_result.gd").new()
	if not popup.configure(_pack,controller._design_size,weapon,amount,_window_trees()):
		popup.free()
		return false
	host.add_child(popup)
	return true

## Legacy partial levels: the existing mastery panel keeps 부분 옵션 복구.
func _native() -> Dictionary:
	var result: Dictionary=_route("open_mastery_native")
	result["handled"]=true
	result["native_panel"]=true
	return result
