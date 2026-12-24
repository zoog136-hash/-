extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 stat investment page: Elixir_All (frame, title, close,
## help) with Elixir_Tab_StatInfo showing Elixir_Tab_StatInfo_Group_Stat:
## 보너스 스탯 (unspent points), one Elixir_List_Stat row per base stat
## (STR/DEX/CON left, INT/WIS/CHA right, the CharacterInfo_StatInfo pairs)
## with its Btn_Up / Btn_Down and maximum pair, and the original
## 스탯 결정 button. CharacterInfo_StatInfo's 능력치 엘릭서 button opens it
## (its Label_Guide names that button as the way to invest stats).
## Up/Down only stage points in this window; 스탯 결정 sends each staged
## point through the existing HUD stat_increase_requested signal, so the
## world's point, base-stat cap (ConstantData MaxStatValue + extension) and
## save rules stay where they are. 엘릭서 (used / limit), 확장 횟수 ("-" before
## the first success) and 확장 show the elixir limit; the button asks in the
## original two-button box and consumable_service.extend_elixir_limit pays, rolls
## and saves. Not connected (left in their original disabled look or hidden):
## 스탯 초기화 (TWILIGHT has no stat reset) and 복용 (the bag's elixir).
const ROOT="UI/Elixir/Elixir_All.csb"
const ROW="UI/Elixir/Elixir_List_Stat.csb"
const TAB="UI/Elixir/Elixir_List_Button.csb"
const ELIXIR=preload("res://scripts/ui/original_ui/source_main_half_elixir_window.gd")

## 엘릭서 제조 tab: the existing production window on the first elixir recipe.
func _production_requested() -> Dictionary:
	var ids: Array[String]=ELIXIR.elixir_recipe_ids(world())
	var host: Object=hud()
	if ids.is_empty() or host==null or not host.has_method("open_crafting"):
		_message("엘릭서 제조식을 찾을 수 없습니다")
		return {"ok":false}
	close()
	host.call("open_crafting",ids[0])
	return {"ok":true,"recipe_id":ids[0],"recipes":ids}
const G="Elixir_Tab_StatInfo/Nd_StatInfo_Group/Elixir_Tab_StatInfo_Group_Stat/"
const LEFT: Array[String]=["STR","DEX","CON"]
const RIGHT: Array[String]=["INT","WIS","CHA"]
const CAP=preload("res://scripts/loot/source_bonus_stat_cap523.gd")
const REVIEW=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const AMOUNT=preload("res://scripts/ui/korean_amount.gd")
## Points staged on this page, by stat name; cleared on close and commit.
const MAX_ROW_SHA="95138afc78987c6f0c83490013e78abe0ea3a50c3448176c661ae9f9c510b4bf"
var staged: Dictionary={}

const DETAIL_ROW="UI/Elixir/Elixir_StatInfo_Detail_Text.csb"
const INFO="Nd_Info_Set/Nd_Info_Elixir/"
const DETAIL_SHA="17b9971310842e2a22d9c8937246cede12c2b733a158e160efd55c2feaa40d27"
var _detail_record: Dictionary={}
var _detail_key: String=""
var _current: Dictionary={}
var _projected: Dictionary={}

# UI52 carries the parent and list. Read only its original 523 text row
# from the existing selected icon pack, not the full decoded scene archive.
func _prepare_info() -> void:
	_current={}
	_projected={}
	if not world().has_method("investment_sheet"):return
	var selection:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return
	var key:=str(_pack.get_instance_id())+"|"+selection
	if key!=_detail_key:
		_detail_record={}
		_detail_key=key
		var file:=FileAccess.open(selection.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
		if file==null:return
		file.seek(81474411)
		var bytes:=file.get_buffer(8233)
		var hash:=HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if hash.finish().hex_encode()!=DETAIL_SHA:return
		var row: Variant=JSON.parse_string(bytes.get_string_from_utf8())
		if row is Dictionary and row.get("nodeTree") is Dictionary:_detail_record=row
	if _detail_record.is_empty():return
	_current=world().investment_sheet({})
	_projected=world().investment_sheet(staged) if not staged.is_empty() else _current

func _read_stage_tree(member: String) -> Dictionary:
	if member==DETAIL_ROW:return _detail_record.nodeTree
	return super._read_stage_tree(member)

func _scene_of(member: String, spec: Dictionary, out: Dictionary, list_key: String="") -> Dictionary:
	if member!=DETAIL_ROW:return super._scene_of(member,spec,out,list_key)
	var bound:=_bind(member,"",[],spec,out,list_key)
	var scene:=Scene.new()
	var scratch: Dictionary={}
	scratch["scene|"+str(_pack.get_instance_id())+"|"+member]=_detail_record
	var configured: Dictionary=scene.configure_nodes(_pack,member,bound.scope,bound.bindings,"",scratch)
	if not configured.get("ok",false):
		scene.free()
		return configured
	return {"ok":true,"scene":scene}

func _fill_info(root: Node2D,out: Dictionary) -> Dictionary:
	var rows: Array=[]
	for label: String in _projected:
		var value: int=_projected[label]
		var delta: int=value-int(_current[label])
		var unit: String="%" if label.ends_with("내성") else ""
		rows.append({"member":DETAIL_ROW,"spec":{
			"Text_Stat":{"role":"source_text","text":label},
			"Text_Value_Modify":{"role":"source_text","visible":delta!=0,"text":("%+d" % delta)+unit},
			"Text_Value":{"role":"source_text","text":str(value)+unit},
			"Text_Value_1":{"exclude":true}}})
	return _fill_list(root,out,INFO+"ListView_Stat",rows,2.0)

func required_members() -> Array[String]:
	return [ROOT,ROW,TAB]

func _root_member() -> String:
	return ROOT

func open(parent: Node) -> Dictionary:
	staged.clear()
	return open_window(parent)

func close() -> void:
	staged.clear()
	super.close()

## {points, cap:{STR:..}, base:{STR:..}, total:{STR:..}} from the world and the HUD
## character state; empty when either is missing.
func _values() -> Dictionary:
	var owner: Object=world()
	var screen: Object=hud()
	if owner==null or screen==null:return {}
	var state: Variant=screen.get("character_state")
	if not state is Dictionary:return {}
	var base: Dictionary={}
	var total: Dictionary={}
	var cap: Dictionary={}
	var service: Object=_service()
	for stat: String in LEFT+RIGHT:
		var value: Variant=owner.get(stat.to_lower()+"_stat")
		if typeof(value)!=TYPE_INT:return {}
		base[stat]=value
		cap[stat]=int(service.stat_cap(stat)) if service!=null else CAP.BASE_LIMIT+int(owner.get("bonus_stat_cap_extension"))
		total[stat]=int(state.get(stat.to_lower(),value))
	var points: Variant=owner.get("stat_points")
	if typeof(points)!=TYPE_INT:return {}
	return {"points":points,"cap":cap,"base":base,"total":total}

func _service() -> Object:
	var owner: Object=world()
	return owner.get("consumable_service") if owner!=null else null

func _staged_total() -> int:
	var sum: int=0
	for stat: String in staged:sum+=int(staged[stat])
	return sum

func _stage() -> Dictionary:
	if _values().is_empty():
		close()
		return _fail("source_stat_window_values_unavailable")
	_prepare_info()
	var result:=super._stage()
	if not result.get("ok",false) and not _projected.is_empty():
		# Optional text or atlas unavailable on older installs.
		_projected={}
		return super._stage()
	return result

func _spec() -> Dictionary:
	var values: Dictionary=_values()
	var pending: int=_staged_total()
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Btn_Help"]={"activate":Callable(self,"_help")}
	spec["Nd_Tab/Btn_Elixir_On"]={"visible":true}
	spec["Nd_Tab/Btn_Elixir_Off"]={"visible":false}
	spec["Nd_Tab/Btn_ElixirProduction_On"]={"visible":false}
	spec["Nd_Tab/Btn_ElixirProduction_Off"]={"visible":not ELIXIR.elixir_recipe_ids(world()).is_empty(),"activate":Callable(self,"_production_requested")}
	spec["Nd_Info_Set"]={"visible":not _projected.is_empty()}
	spec["Nd_Info_Set/Nd_Info_Achievement"]={"exclude":true}
	spec["Nd_Info_Set/Nd_Info_Elixir"]={"visible":true}
	spec[INFO+"Btn_Achievement"]={"exclude":true}
	spec[INFO+"Sp_Light_0"]={"exclude":true}
	spec["Elixir_Tab_Recipe"]={"exclude":true}
	spec["Elixir_Popup_ItemSet"]={"exclude":true}
	spec["Elixir_Tab_StatInfo_Group_Elixir"]={"visible":false}
	spec[G+"Nd_StatInfo/Nd_Etc/Text_Bonus_Value"]={"role":"source_text","text":str(int(values.get("points",0))-pending)}
	_elixir_spec(spec)
	spec[G+"Nd_Amount_Elixir"]={"visible":false}
	# The original swaps 스탯 초기화 for 스탯 결정 while points are staged.
	spec[G+"Nd_StatInfo/Btn_Stat_Reset"]={"visible":pending==0,"displaystate":false,"activate":Callable(self,"_reset")}
	spec[G+"Nd_StatInfo/Btn_Stat_Reset/Normal"]={"visible":false}
	spec[G+"Nd_StatInfo/Btn_Stat_Reset/Disabled"]={"visible":true}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision"]={"visible":pending>0,"activate":Callable(self,"_decide")}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision/Normal"]={"visible":true}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision/Disabled"]={"visible":false}
	return spec

func _elixir_spec(spec: Dictionary) -> void:
	var service: Object=_service()
	var shown: bool=service!=null
	var etc: String=G+"Nd_StatInfo/Nd_Etc/"
	var button: String=G+"Nd_StatInfo/Btn_Elixir_Extand"
	spec[etc+"Text_Elixir"]={"visible":shown}
	spec[etc+"Nd_ElixirExtand"]={"visible":shown}
	if not shown:
		spec[etc+"Text_Elixir_Value"]={"visible":false}
		spec[button]={"visible":false}
		return
	var step: int=service.elixir_extension
	var last: int=service.ELIXIR_EXTENSION.MAX_STEPS
	spec[etc+"Text_Elixir_Value"]={"role":"source_text","text":"%d / %d" % [service.elixirs_used,service.elixir_limit()]}
	spec[etc+"Nd_ElixirExtand/Nd_Extand_On"]={"visible":step>0}
	spec[etc+"Nd_ElixirExtand/Nd_Extand_Off"]={"visible":step==0}
	spec[etc+"Nd_ElixirExtand/Nd_Extand_On/Text_Elixir_Value_0"]={"role":"source_text","text":"%d / %d" % [step,last]}
	spec[button]={"visible":true,"activate":Callable(self,"_extend"),"displaystate":step<last}
	spec[button+"/Normal"]={"visible":step<last}
	spec[button+"/Disabled"]={"visible":step>=last}

## 확장: the original question (UITextData 49464) with this step's payment.
func _extend() -> Dictionary:
	var service: Object=_service()
	if service==null:return {"ok":false}
	var refusal: String=service.elixir_extension_refusal()
	if not refusal.is_empty():
		_message(refusal)
		return {"ok":false,"message":refusal}
	var quote: Dictionary=service.elixir_extension_quote()
	var step: int=service.elixir_extension
	var body: String="엘릭서 복용 가능 수량을 확장하시겠습니까?\n성공 시 엘릭서 초과 복용 수량이 %d 증가하며\n실패 시 재화가 소모됩니다.(성공 확률:%s%%)\n지불 %s %s · 보유 %s" % [
		int(quote.step.after)-step,String.num(100.0*float(quote.step.chance)/float(service.ELIXIR_EXTENSION.CHANCE_SCALE)).trim_suffix(".0"),
		quote.price,AMOUNT.full(int(quote.step.cost)),AMOUNT.full(int(quote.held))]
	REVIEW.request(hud(),"엘릭서 확장",body,"확인",func(_count: int=1) -> void:
		service.extend_elixir_limit(step)
		if is_open():_stage())
	return {"ok":true,"quoted":body}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var values: Dictionary=_values()
	var tabs: Dictionary=_fill_list(root,out,"Elixir_Tab_StatInfo/Nd_Tab/ListView_Elixir",[
		{"member":TAB,"spec":{"Panel/Btn_Normal":{"visible":false},"Panel/Btn_Pressed":{"visible":true,"activate":Callable(self,"_ignore")},"Panel/Icon_New":{"visible":int(values.points)>0}}},
		{"member":TAB,"spec":{"Panel/Btn_Normal":{"activate":Callable(self,"_route").bind("open_half_elixir")},"Panel/Btn_Pressed":{"visible":false},
			"Btn_Normal/Label_Normal":{"role":"source_text","text":"하프 엘릭서"}}}])
	if not tabs.get("ok",false):return tabs
	var has_max: bool=_pack.manifest.files.get(ROW,{}).get("sha256","")==MAX_ROW_SHA
	for pair: Array in [["ListView_StatInfo_Left",LEFT],["ListView_StatInfo_Right",RIGHT]]:
		var rows: Array=[]
		for stat: String in pair[1]:rows.append({"member":ROW,"spec":_row_spec(stat,values,has_max)})
		var listed: Dictionary=_fill_list(root,out,G+"Nd_StatInfo/"+str(pair[0]),rows)
		if not listed.get("ok",false):return listed
		if not has_max:continue
		for row: Node2D in listed.scenes:
			_show_max_buttons(row)
	if not _projected.is_empty():
		var info:=_fill_info(root,out)
		if not info.get("ok",false):return info
	return {"ok":true,"points":int(values.points),"staged":staged.duplicate(),"cap":values.cap}

## The two On clips occupy separate frame ranges and each resets the
## other face to transparent. Preserve both final opacities and DownMax's
## expanded position. The UpMax end position overlaps Btn_Up, so retain
## its original inner slot while both actions are available.
static func _show_max_buttons(row: Node2D) -> void:
	var up: Node2D=row.source_nodes[2504]
	var inner: Vector2=up.position
	row.seek_frame(22.0)
	var on: Array=up.get_meta("source_rgba").duplicate()
	row.seek_frame(62.0)
	up.position=inner
	up.set_meta("source_rgba",on)
	row._sync_source_display(up,row._display_above(up,row._source_parent_display()))

func _row_spec(stat: String, values: Dictionary, has_max: bool=true) -> Dictionary:
	var added: int=int(staged.get(stat,0))
	var base: int=int(values.base[stat])+added
	var free: int=int(values.points)-_staged_total()
	var can_up: bool=free>0 and base<int(values.cap[stat])
	var spec: Dictionary={"Panel_StatInfo/Text_Title":{"role":"source_text","text":stat},
		"Panel_StatInfo/Text_Title_Value":{"role":"source_text","text":"%d (%d)" % [base,int(_projected.get(stat,int(values.total[stat])+added))]},
		# Their disabledData is the Cocos Studio Default/Button_Disable.png
		# placeholder (a grey block): an unavailable arrow is hidden instead.
		"Panel_StatInfo/Btn_Up":{"activate":Callable(self,"_step").bind(stat,1),"visible":can_up},
		"Panel_StatInfo/Btn_Down":{"activate":Callable(self,"_step").bind(stat,-1),"visible":added>0},
		# The 24 x 24 packed rectangle is padded to the original 48 x 48
		# canvas by atlas_pixels before the button's scale9 caps are applied.
		"Nd_Btn_Max/Btn_UpMax":{"enabled_variants_only":true,"activate":_maximum.bind(stat,true),"visible":can_up},
		"Nd_Btn_Max/Btn_DownMax":{"enabled_variants_only":true,"activate":_maximum.bind(stat,false),"visible":added>0}}

	if not has_max:
		spec.erase("Nd_Btn_Max/Btn_UpMax")
		spec.erase("Nd_Btn_Max/Btn_DownMax")
		spec["Panel_StatInfo/Nd_Btn_Max"]={"exclude":true}
	return spec

func _maximum(stat: String, increase: bool) -> Dictionary:
	# _step also checks the current remaining points and cap at release.
	return _step(stat, 1 if increase else -1,true)

## Stages up to `delta` points on `stat` within the unspent points and the
## base-stat cap (negative: unstage). Nothing is written until 스탯 결정.
func _step(stat: String, delta: int, maximum: bool=false) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var values: Dictionary=_values()
	if values.is_empty():return _fail("source_stat_window_values_unavailable")
	var added: int=int(staged.get(stat,0))
	var next: int=added
	if delta>0:
		var free: int=int(values.points)-_staged_total()
		var room: int=int(values.cap[stat])-int(values.base[stat])-added
		if free<=0:
			_message("남은 스탯 포인트가 없습니다")
			return {"ok":false,"code":"no_points"}
		if room<=0:
			_message("%s 기본 스탯 상한 %d에 도달했습니다" % [stat,int(values.cap[stat])])
			return {"ok":false,"code":"cap"}
		next=added+(mini(free,room) if maximum else mini(delta,mini(free,room)))
	else:
		next=0 if maximum else maxi(0,added+delta)
	if next==added:return {"ok":true,"changed":false}
	if next==0:staged.erase(stat)
	else:staged[stat]=next
	return _stage()

## 스탯 결정: each staged point goes through the existing stat request.
func _decide() -> Dictionary:
	var screen: Object=hud()
	if screen==null or not screen.has_signal("stat_increase_requested"):return _fail("source_stat_window_request_unavailable")
	var applied: int=0
	var order: Array[String]=LEFT+RIGHT
	for stat: String in order:
		for _point: int in range(int(staged.get(stat,0))):
			var before: int=int(world().get("stat_points"))
			screen.emit_signal("stat_increase_requested",stat)
			if int(world().get("stat_points"))<before:applied+=1
	staged.clear()
	if is_open():_stage()
	return {"ok":true,"applied":applied}

func _reset() -> Dictionary:
	_message("스탯 초기화는 지원하지 않습니다")
	return {"ok":false,"code":"stat_reset_unavailable"}

func _help() -> Dictionary:
	var shown: Dictionary=_open_help(HelpBox.ELIXIR)
	return {"ok":true,"original_help":shown.get("handled",false)}
