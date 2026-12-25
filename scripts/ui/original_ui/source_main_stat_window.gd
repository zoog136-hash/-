extends "res://scripts/ui/original_ui/source_main_elixir_window.gd"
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
## save rules stay where they are. 복 용 (or an 엘릭서 used from the bag) takes
## one held 엘릭서: its one point is staged the same way and 스탯 결정 uses that
## elixir on the chosen stat (consumable_service.apply_owned_elixir: its limit,
## debit and save). 확장 횟수 ("-" before the first success) and 확장 raise the
## elixir limit: the button asks in the original two-button box and
## consumable_service.extend_elixir_limit pays, rolls and saves.
## 스탯 초기화 spends one 회상의 촛불 through stat_reset523.gd. Not connected: the
## original's LFE / DTH rows, which stay hidden.
const ROW="UI/Elixir/Elixir_List_Stat.csb"
const G="Elixir_Tab_StatInfo/Nd_StatInfo_Group/Elixir_Tab_StatInfo_Group_Stat/"
const LEFT: Array[String]=["STR","DEX","CON"]
const RIGHT: Array[String]=["INT","WIS","CHA"]
const CAP=preload("res://scripts/loot/source_bonus_stat_cap523.gd")
const REVIEW=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const AMOUNT=preload("res://scripts/ui/korean_amount.gd")
const STAT_RESET=preload("res://scripts/growth/stat_reset523.gd")
const ELIXIR_CLASS: int=4151
const MAX_ROW_SHA="95138afc78987c6f0c83490013e78abe0ea3a50c3448176c661ae9f9c510b4bf"
## Points staged on this page, by stat name; cleared on close and commit.
var staged: Dictionary={}

var _current: Dictionary={}
var _projected: Dictionary={}
var _shown: Dictionary={}
var _rows: Dictionary={}
var _tab_row: Dictionary={}
## The 엘릭서 being used: {uid, receipt, remaining}; empty while unspent points
## are distributed.
var _elixir: Dictionary={}

func _prepare_info() -> void:
	_current={}
	_projected={}
	if not _extended() or not world().has_method("investment_sheet"):return
	_current=world().investment_sheet({})
	_projected=world().investment_sheet(staged) if not staged.is_empty() else _current

func _sheets() -> Array[Dictionary]:
	return [_current,_projected]

func required_members() -> Array[String]:
	return [ROOT,ROW,TAB]

## `elixir`: the held 엘릭서 the bag's 사용 opens this page for.
func open(parent: Node, elixir: Dictionary={}) -> Dictionary:
	staged.clear()
	_elixir=elixir
	var opened: Dictionary=open_window(parent)
	if opened.get("handled",false) and not elixir.is_empty():_message(TEXT_CHOOSE)
	return opened

func close() -> void:
	staged.clear()
	_elixir={}
	_rows={}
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
	var consumables: Object=_consumables()
	for stat: String in LEFT+RIGHT:
		var value: Variant=owner.get(stat.to_lower()+"_stat")
		if typeof(value)!=TYPE_INT:return {}
		base[stat]=value
		# One stat's own limit (엘릭서 확장, 오버 파워: STR +10). An 엘릭서 has the
		# limit without the skill and its own refusals: no room then.
		if not _elixir.is_empty():cap[stat]=int(consumables.stat_cap(stat)) if consumables.elixir_refusal(stat).is_empty() else value
		else:cap[stat]=int(owner.call("base_stat_limit",stat)) if owner.has_method("base_stat_limit") else CAP.BASE_LIMIT+int(owner.get("bonus_stat_cap_extension"))
		total[stat]=int(state.get(stat.to_lower(),value))
	var points: Variant=owner.get("stat_points")
	if typeof(points)!=TYPE_INT:return {}
	return {"points":points if _elixir.is_empty() else 1,"cap":cap,"base":base,"total":total}

func _staged_total() -> int:
	var sum: int=0
	for stat: String in staged:sum+=int(staged[stat])
	return sum

func _consumables() -> Object:
	return world().get("consumable_service") if world()!=null else null

func _stage() -> Dictionary:
	if _values().is_empty():
		close()
		return _fail("source_stat_window_values_unavailable")
	_prepare_info()
	return super._stage()

func _spec() -> Dictionary:
	var values: Dictionary=_values()
	var pending: int=_staged_total()
	var spec: Dictionary=_shared_spec()
	spec["Elixir_Tab_StatInfo_Group_Elixir"]={"visible":false}
	spec[G+"Nd_StatInfo/Nd_Etc/Text_Bonus_Value"]={"role":"source_text","text":str(int(values.get("points",0))-pending)}
	var consumables: Object=_consumables()
	_elixir_spec(spec)
	var held: bool=not _take_rows().is_empty()
	spec[G+"Nd_Amount_Elixir"]={"visible":consumables!=null and _extended()}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus"]={"activate":Callable(self,"_take_requested")}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Normal"]={"visible":held}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Disable"]={"visible":not held}
	# The original swaps 스탯 초기화 for 스탯 결정 while points are staged.
	spec[G+"Nd_StatInfo/Btn_Stat_Reset"]={"visible":pending==0,"activate":Callable(self,"_reset")}
	spec[G+"Nd_StatInfo/Btn_Stat_Reset/Normal"]={"visible":true}
	spec[G+"Nd_StatInfo/Btn_Stat_Reset/Disabled"]={"visible":false}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision"]={"visible":pending>0,"activate":Callable(self,"_decide")}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision/Normal"]={"visible":true}
	spec[G+"Nd_StatInfo/Btn_Stat_Decision/Disabled"]={"visible":false}
	_shown=spec
	return spec

func _elixir_spec(spec: Dictionary) -> void:
	var service: Object=_consumables()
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
	var service: Object=_consumables()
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
		if is_open():refresh())
	return {"ok":true,"quoted":body}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var values: Dictionary=_values()
	var tabs: Dictionary=_page_tabs(root,out,false,int(values.points)>0)
	if not tabs.get("ok",false):return tabs
	_tab_row={"scene":tabs.scenes[0],"out":tabs.outs[0]}
	_rows={}
	var has_max: bool=_pack.manifest.files.get(ROW,{}).get("sha256","")==MAX_ROW_SHA
	for pair: Array in [["ListView_StatInfo_Left",LEFT],["ListView_StatInfo_Right",RIGHT]]:
		var rows: Array=[]
		for stat: String in pair[1]:rows.append({"member":ROW,"spec":_row_spec(stat,values,has_max)})
		var listed: Dictionary=_fill_list(root,out,G+"Nd_StatInfo/"+str(pair[0]),rows)
		if not listed.get("ok",false):return listed
		for index: int in rows.size():_rows[pair[1][index]]={"scene":listed.scenes[index],"out":listed.outs[index],"spec":rows[index].spec}
		if not has_max:continue
		for row: Node2D in listed.scenes:
			_show_max_buttons(row)
	var info: Dictionary=_fill_info(root,out)
	if not info.get("ok",false):return info
	if _panel!="stats":
		var achieved: Dictionary=_fill_achieved(root,out)
		if not achieved.get("ok",false):return achieved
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

	if added>0:spec["Panel_StatInfo/Text_Title_Value"]["color"]=STAGED_COLOR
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
			_message("%s 기본 스탯 상한 %d에 도달했습니다" % [stat,int(values.cap[stat])] if _elixir.is_empty() else _consumables().elixir_refusal(stat))
			return {"ok":false,"code":"cap"}
		next=added+(mini(free,room) if maximum else mini(delta,mini(free,room)))
	else:
		next=0 if maximum else maxi(0,added+delta)
	if next==added:return {"ok":true,"changed":false}
	if next==0:staged.erase(stat)
	else:staged[stat]=next
	return {"ok":true,"changed":true} if _update_values() else _stage()

## Writes only what a press changed: the arrows and numbers of the stat rows,
## the counters, the buttons and the values of the right panel.
func _update_values() -> bool:
	if not is_open() or _rows.is_empty():return false
	var values: Dictionary=_values()
	if values.is_empty():return false
	_prepare_info()
	var has_max: bool=_pack.manifest.files.get(ROW,{}).get("sha256","")==MAX_ROW_SHA
	var before: Dictionary=_shown
	if not _apply_changed_bindings(_scene,_out,before,_spec()):return false
	for stat: String in _rows:
		if not _update_row(_rows[stat],_row_spec(stat,values,has_max)):return false
	var mark: Dictionary=_locate(_tab_row.scene,_tab_row.out,"Panel/Icon_New")
	if mark.get("ok",false):mark.player.set_bound_visible(mark.offset,int(values.points)>0)
	_update_info()
	_update_take()
	return true

## The game asks for this after a level, an elixir or a stat change.
func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	if _recipe!=null:_recipe.refresh()
	return {"ok":true,"handled":true} if _update_values() else _stage()

## --- 엘릭서 복용 (엘릭서 #4151) ----------------------------------------------
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const TEXT_CHOOSE="엘릭서로 올릴 스탯을 고르고 스탯 결정을 누르세요"

func _take_rows() -> Array:
	var rows: Array=[]
	var owner: Object=world()
	if _consumables()==null or not owner.get("item_instances") is Dictionary:return rows
	for uid: String in owner.item_instances:
		var entry: Dictionary=owner.item_instances[uid]
		if int((entry.get("record",{}) as Dictionary).get("source_item_class_id",0))!=ELIXIR_CLASS or not entry.has(STACK.RECEIPT):continue
		if owner._item_locked(str(entry.name),uid) or owner._item_locked(str(entry.name)):continue
		var owned: Dictionary=STACK.proof_entry(entry,uid)
		if owned.is_empty() or int(owned.remaining)<=0:continue
		# One elixir, one stat: the original popup's 전체 복용 has no use here.
		rows.append({"id":ELIXIR_CLASS,"name":str(entry.name).get_slice(" · 원본#",0),"held":int(owned.remaining),"all":0,"many":false,
			"use":func(_doses: int) -> Dictionary:return _choose(uid,owned)})
		break
	return rows

func _take_requested() -> Dictionary:
	if _take.is_empty() and _take_rows().is_empty():
		_message("사용할 엘릭서가 없습니다")
		return {"ok":false}
	return _toggle_take()

func _choose(uid: String, owned: Dictionary) -> Dictionary:
	var consumables: Object=_consumables()
	if int(consumables.elixirs_used)>=int(consumables.elixir_limit()):
		_message(consumables.elixir_refusal(LEFT[0]))
		return {"ok":false,"code":"elixir_limit"}
	staged.clear()
	_elixir={"uid":uid,"receipt":owned.receipt.duplicate(true),"remaining":int(owned.remaining)}
	_close_take()
	_message(TEXT_CHOOSE)
	return refresh()

## 스탯 결정: each staged point goes through the existing stat request; the
## point of an 엘릭서 goes to its own owner.
func _decide() -> Dictionary:
	if not _elixir.is_empty():
		if staged.is_empty():return {"ok":false,"code":"no_points"}
		var used: bool=_consumables().apply_owned_elixir(str(staged.keys()[0]),str(_elixir.uid),_elixir.receipt,int(_elixir.remaining))
		staged.clear()
		_elixir={}
		if is_open():refresh()
		return {"ok":used,"elixir":true}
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
	if is_open():refresh()
	return {"ok":true,"applied":applied}

func _reset() -> Dictionary:
	var asked: Dictionary=STAT_RESET.open(world(),"",func() -> void:
		if is_open():refresh())
	if not asked.ok:_message(str(asked.reason))
	return asked
