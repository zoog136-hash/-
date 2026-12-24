extends "res://scripts/ui/original_ui/source_main_elixir_window.gd"
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const DOSES=preload("res://scripts/growth/half_elixir_doses523.gd")
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const WindowTexts=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
## The 능력치 page of the original 523 엘릭서 window (하프 엘릭서): Elixir_All with
## Elixir_Tab_StatInfo_Group_Elixir: 능력치 포인트 (points left), 하프 엘릭서
## (taken / most), 확장 횟수, one Elixir_List_Elixir row per ability, filled column
## by column in table order (HelpBox_Elixir pages 2-3), and 복 용 / 확 장 /
## 능력치 초기화. The arrows of a row only stage points in this window; 능력치
## 결정, which then stands in the place of 능력치 초기화, invests them.
## Every action is the existing world.half_elixir request -> execute
## (scripts/growth/half_elixir_view.gd), so revision/nonce checks, costs and
## saves stay there. The context picker and the 523 ZIP install stay in the
## TWILIGHT view: without a chosen context the window does not open.
const ROW="UI/Elixir/Elixir_List_Elixir.csb"
const G="Elixir_Tab_StatInfo/Nd_StatInfo_Group/Elixir_Tab_StatInfo_Group_Elixir/"
const MAX_COLOR: Array=[255,0,0]
## [original table, ID, the same sentence when the tables are absent]
const TEXT_EXTEND: Array=["UITextData_Korean",49474,"능력치 포인트를 확장하시겠습니까?\\n성공 시 일부 능력치의 분배 가능 포인트가 증가하며\\n실패 시 재화가 소모됩니다. (성공 확률:{1}%)"]
const TEXT_EXTEND_LATER: Array=["UITextData_Korean",49484,"하프 엘릭서 {}포인트 복용 이후부터 확장 가능합니다."]
## Points staged on this page: bonus ID -> purchases; cleared on close.
var staged: Dictionary={}
var _shown: Dictionary={}
var _rows: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT,ROW,TAB]

func close() -> void:
	staged.clear()
	_rows={}
	super.close()

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("half_elixir") if owner!=null else null

func open(parent: Node, item_name: String="") -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_half_elixir_runtime_unavailable")
	runtime.source=runtime.source_for(runtime.state)
	if not item_name.is_empty():
		# A bag selection keeps the account's existing source and context.
		if not _context_ready():return _fail("source_half_elixir_context_required")
		var action: Dictionary=runtime.item_action(item_name)
		if action.is_empty():return _fail("source_half_elixir_item_not_found")
		var opened: Dictionary=open_window(parent)
		if opened.get("handled",false):
			_quote(runtime.request(action.action,action.id),item_name+" 1개를 사용합니다. 실제 소유권과 원본 레벨 조건을 다시 확인합니다.")
		return opened
	# No source recorded yet: link the bundled 523 definitions (no copy).
	if runtime.source==null and str(runtime.state.get("source_sha256","")).is_empty() and runtime.has_method("link_bundled"):
		runtime.link_bundled()
		runtime.source=runtime.source_for(runtime.state)
	# Without a source the TWILIGHT view opens instead (install).
	# A source without a chosen context takes the default one (TWILIGHT 근사):
	# a local game has no server, so the menu opened the TWILIGHT view every time.
	if runtime.source!=null and not _context_ready():apply_default_context()
	if not _context_ready():return _fail("source_half_elixir_context_required")
	return open_window(parent)

## TWILIGHT 근사: the original ServerLimit context ("region:world") of a local
## game is the Korean service's world 1 (KR:1), else the first KR world, else
## the first pair. Only while nothing is invested (the runtime refuses a
## context change over allocations).
static func default_context(pairs: Array) -> String:
	if pairs.has("KR:1"):return "KR:1"
	for pair: Variant in pairs:
		if str(pair).begins_with("KR:"):return str(pair)
	return str(pairs[0]) if not pairs.is_empty() else ""

func apply_default_context() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or runtime.source==null:return _fail("source_half_elixir_runtime_unavailable")
	if not (runtime.state.get("allocations",{}) as Dictionary).is_empty():return _fail("source_half_elixir_context_locked")
	var pair: String=default_context(runtime.source.pairs)
	if pair.is_empty():return _fail("source_half_elixir_context_missing")
	return runtime.execute(runtime.request("context",pair))

## True while the runtime has a source and the saved context is one of its
## pairs. Every action is refused (no crash) otherwise.
func _context_ready() -> bool:
	var runtime: Object=_runtime()
	return runtime!=null and runtime.source!=null and runtime.source.pairs.has(runtime.state.context)

## A refresh after the context is gone (load, reset) closes the window
## instead of reading a missing source.
func _stage() -> Dictionary:
	if not _context_ready():
		close()
		return _fail("source_half_elixir_context_required")
	return super._stage()

func _refused() -> Dictionary:
	_message("지역과 월드를 먼저 선택해 주세요")
	return {"ok":false,"code":"source_half_elixir_context_required"}

func _staged_cost() -> int:
	var cost: int=0
	for id: String in staged:cost+=int(staged[id])*int(_runtime().source.rules[id].raw.Cost)
	return cost

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var source: Object=runtime.source
	var state: Dictionary=runtime.state
	var spec: Dictionary=_shared_spec()
	spec["Elixir_Tab_StatInfo_Group_Stat"]={"visible":false}
	var used: int=runtime.points_used()
	var points: int=int(state.points)
	var etc: String=G+"Nd_ElixirInfo/Nd_Etc/"
	spec[etc+"Text_Point_Value"]={"role":"source_text","text":str(points-used-_staged_cost())}
	spec[etc+"Text_Elixir_Value"]={"role":"source_text","text":"%d / %d" % [points,runtime.capacity(state,source)]}
	# Not extended yet: the original grey "-".
	var extended: bool=int(state.extension)>0
	for pair: Array in [["Nd_PointExtand/","Text_Bonus_Value_0_0",str(int(state.extension))],["Nd_ElixirExtand/","Text_Elixir_Value_0","%d / %d" % [_extend_count(),source.costs.size()]]]:
		spec[etc+pair[0]+"Nd_Extand_On"]={"visible":extended}
		spec[etc+pair[0]+"Nd_Extand_Off"]={"visible":not extended}
		spec[etc+pair[0]+"Nd_Extand_On/"+pair[1]]={"role":"source_text","text":pair[2]}
	var next: Dictionary=source.costs.get(int(state.extension),{})
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand"]={"activate":Callable(self,"_extend"),"displaystate":not next.is_empty()}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand/Normal"]={"visible":not next.is_empty()}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand/Disabled"]={"visible":next.is_empty()}
	var can_reset: bool=not source.resets.is_empty() and used>0
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset"]={"visible":staged.is_empty(),"activate":Callable(self,"_reset"),"displaystate":can_reset}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset/Normal"]={"visible":can_reset}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset/Disabled"]={"visible":not can_reset}
	# As on the 스 탯 page: 결정 takes the place of 초기화 while points are staged.
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Decision"]={"visible":not staged.is_empty(),"activate":Callable(self,"_decide")}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Decision/Normal"]={"visible":true}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Decision/Disabled"]={"visible":false}
	var charge: String=_charge_id()
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus"]={"activate":Callable(self,"_charge"),"displaystate":not charge.is_empty()}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Normal"]={"visible":not charge.is_empty()}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Disable"]={"visible":charge.is_empty()}
	_shown=spec
	return spec

## 확장 횟수: the steps done, not the points they gave.
func _extend_count() -> int:
	var steps: int=0
	for cost: Dictionary in _runtime().source.costs.values():
		if int(cost.AfterExtendPoint)<=int(_runtime().state.extension):steps+=1
	return steps

## The first charge item the player owns (the existing view lists them all).
func _charge_id() -> String:
	var runtime: Object=_runtime()
	if not _context_ready():return ""
	for id: String in runtime.source.charges:
		if int(world().inventory.get(str(runtime.source.charges[id].name),0))>0 or not _held(id).is_empty():return id
	return ""

## The bag's own stack of this original item: {uid, owned}. The bag keeps it
## under its receipt ("하프 엘릭서 · 원본#185094"), not under the plain name.
func _held(id: String) -> Dictionary:
	var owner: Object=world()
	for uid: String in owner.item_instances:
		var entry: Dictionary=owner.item_instances[uid]
		if int(entry.get("record",{}).get("source_item_class_id",0))!=int(id) or not entry.has(STACK.RECEIPT):continue
		if owner._item_locked(str(entry.name),uid) or owner._item_locked(str(entry.name)):continue
		var owned: Dictionary=STACK.proof_entry(entry,uid)
		if not owned.is_empty() and int(owned.remaining)>0:return {"uid":uid,"name":str(entry.name),"owned":owned}
	return {}

## The bag's own use of that stack (its checks, debit and save), then refresh.
func _use_held(held: Dictionary, description: String, use: Callable) -> Dictionary:
	FeatureReview.request(hud(),"하프 엘릭서",description,"확인",func(_count: int) -> void:
		var result: Dictionary=use.call()
		_message(str(result.get("message",result.get("reason",""))))
		if result.get("ok",false):
			world()._update_hud()
			hud().refresh_inventory(world().inventory)
		refresh())
	return {"ok":true,"quoted":"held","uid":held.uid}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var tabs: Dictionary=_page_tabs(root,out,true)
	if not tabs.get("ok",false):return tabs
	var ids: Array=half_ids(_runtime().source.profile(_runtime().state.context))
	_rows={}
	var half: int=ceili(float(ids.size())/2.0)
	for pair: Array in [["ListView_StatInfo_Left",ids.slice(0,half)],["ListView_StatInfo_Right",ids.slice(half)]]:
		var listed: Dictionary=_virtual_list(root,out,G+"Nd_ElixirInfo/"+str(pair[0]),pair[1],_row_geometry(ROW).size,_build_row)
		if not listed.get("ok",false):return listed
	var info: Dictionary=_fill_info(root,out)
	if not info.get("ok",false):return info
	if _panel!="stats":
		var achieved: Dictionary=_fill_achieved(root,out)
		if not achieved.get("ok",false):return achieved
	return {"ok":true,"rows":ids.size(),"points":int(_runtime().state.points),"used":_runtime().points_used(),"extension":int(_runtime().state.extension),"context":str(_runtime().state.context)}

## Only the rows in and next to the view are mounted (source_main_window_kit.gd).
func _build_row(id: String, list_key: String) -> Dictionary:
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	var out: Dictionary={}
	var spec: Dictionary=_row_spec(id)
	var built: Dictionary=_scene_of(ROW,spec,out,list_key)
	if built.get("ok",false):
		_rows[id]={"scene":built.scene,"out":out,"spec":spec}
		built["origin"]=_row_geometry(ROW).origin
		_fit_title(built.scene,out,spec["Panel_ElixirInfo/Text_Title"].text)
	_stage_trees=trees
	return built

## A long name is drawn smaller, clear of the value beside it, as on the
## original page (PVP 근거리 회피력 in HelpBox_Elixir 2).
const TITLE_ROOM: float=118.0
func _fit_title(scene: Node2D, out: Dictionary, title: String) -> void:
	var located: Dictionary=_locate(scene,out,"Panel_ElixirInfo/Text_Title")
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not node is Node2D or not node.has_meta("source_text"):return
	var label: Object=node.get_meta("source_text")
	var width: float=(label.original_font as Font).get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,int(label.original_options.fontSize)).x
	if width>TITLE_ROOM:(node as Node2D).scale*=TITLE_ROOM/width

func _virtual_row_freed(scene: Node2D) -> void:
	for id: String in _rows.keys():
		if is_same(_rows[id].scene,scene):_rows.erase(id)

func _row_spec(id: String) -> Dictionary:
	var runtime: Object=_runtime()
	var rule: Dictionary=runtime.source.rules[id]
	var added: int=int(staged.get(id,0))
	var count: int=int(runtime.state.allocations.get(id,0))+added
	var cost: int=int(rule.raw.Cost)
	var cap: int=int(runtime.source.cap(id,int(runtime.state.extension)))
	var full: bool=(count+1)*cost>cap
	var spec: Dictionary={"Panel_ElixirInfo/Text_Title":{"role":"source_text","text":half_label(rule)},
		"Panel_ElixirInfo/Text_Title_Value":{"role":"source_text","text":"%d/%d" % [count*cost,cap]},
		"Panel_ElixirInfo/Text_Title_ExtendValue":{"role":"source_text","visible":true,"text":_effect_text(id,count)},
		"Panel_ElixirInfo/Text_Title_Max":{"visible":full},
		"Panel_ElixirInfo/Text_Point":{"visible":true},
		"Panel_ElixirInfo/Text_Point_Value":{"role":"source_text","visible":true,"text":str(cost)},
		"Panel_ElixirInfo/Btn_Down":{"visible":added>0,"activate":Callable(self,"_step").bind(id,-1)},
		"Panel_ElixirInfo/Btn_Up":{"visible":not full,"activate":Callable(self,"_step").bind(id,1)}}
	if added>0:spec["Panel_ElixirInfo/Text_Title_Value"]["color"]=STAGED_COLOR
	if full:spec["Panel_ElixirInfo/Text_Title_ExtendValue"]["color"]=MAX_COLOR
	return spec

func _effect_text(id: String, count: int) -> String:
	var value: float=float(_runtime().source.effect(id,count).value)
	var unit: String="%" if str(_runtime().source.rules[id].type).ends_with("Percent") or not str(_runtime().source.rules[id].target).is_empty() else ""
	var amount: String=str(int(value)) if value==floorf(value) else str(value)
	return ("+" if value>0.0 else "")+amount+unit

## Writes only what a press changed: the row, the counters, the buttons.
func _update_values(ids: Array) -> bool:
	if not is_open() or _rows.is_empty():return false
	var before: Dictionary=_shown
	if not _apply_changed_bindings(_scene,_out,before,_spec()):return false
	for id: String in ids:
		if _rows.has(id) and not _update_row(_rows[id],_row_spec(id)):return false
	_update_take()
	return true

## The game asks for this after an elixir, an investment or a level change.
func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	if not _context_ready():return _stage()
	if _recipe!=null:_recipe.refresh()
	if not _update_values(_rows.keys()):return _stage()
	_update_info()
	if _panel!="stats":return _fill_achieved(_scene,_out)
	return {"ok":true,"handled":true}

## Stages one purchase more or less; nothing is written until 능력치 결정.
func _step(id: String, delta: int) -> Dictionary:
	if not _context_ready():return _refused()
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var runtime: Object=_runtime()
	var added: int=int(staged.get(id,0))
	if delta<0 and added==0:return {"ok":true,"changed":false}
	if delta>0:
		var cost: int=int(runtime.source.rules[id].raw.Cost)
		if (int(runtime.state.allocations.get(id,0))+added+1)*cost>int(runtime.source.cap(id,int(runtime.state.extension))):return {"ok":false,"code":"cap"}
		if runtime.points_used()+_staged_cost()+cost>int(runtime.state.points):
			_message("능력치 포인트가 부족합니다")
			return {"ok":false,"code":"no_points"}
	if added+delta==0:staged.erase(id)
	else:staged[id]=added+delta
	return {"ok":true,"changed":true} if _update_values([id]) else _stage()

## 능력치 결정: each staged ability through the existing invest request.
func _decide() -> Dictionary:
	if not _context_ready():return _refused()
	var applied: int=0
	var message: String=""
	for id: String in staged.keys():
		while staged.has(id):
			var count: int=mini(100,int(staged[id]))
			var outcome: Dictionary=_runtime().execute(_runtime().request("invest",id,count))
			message=str(outcome.get("message",""))
			if not outcome.get("ok",false):
				_message(message)
				refresh()
				return {"ok":false,"applied":applied}
			applied+=count
			staged[id]=int(staged[id])-count
			if int(staged[id])<=0:staged.erase(id)
	_message(message)
	refresh()
	return {"ok":true,"applied":applied}

func _quote(command: Dictionary, description: String) -> Dictionary:
	if command.is_empty() or not command.get("ok",true):
		_message(str(command.get("message","요청할 수 없습니다")))
		return {"ok":false}
	var runtime: Object=_runtime()
	FeatureReview.request(hud(),"하프 엘릭서",description,"확인",func(_count: int) -> void:
		var outcome: Dictionary=runtime.execute(command)
		_message(str(outcome.get("message","")))
		refresh())
	return {"ok":true,"quoted":str(command.get("action",""))}

func _extend() -> Dictionary:
	if not _context_ready():return _refused()
	var runtime: Object=_runtime()
	var next: Dictionary=runtime.source.costs.get(int(runtime.state.extension),{})
	if next.is_empty():
		_message("더 이상 확장할 수 없습니다")
		return {"ok":false}
	var least: int=runtime.source.constant("HalfElixirMinimumPointForExtend",runtime.state.context)
	if int(runtime.state.points)<least:
		_message(WindowTexts.original_text(TEXT_EXTEND_LATER).replace("{}",str(least)))
		return {"ok":false,"code":"extend_later"}
	var chance: float=100.0*float(next.Probability)/float(runtime.policy.probability_divisor)
	var body: String=WindowTexts.original_text(TEXT_EXTEND).replace("{1}",WindowTexts.chance_value(chance)).replace("\\n","\n")
	return _quote(runtime.request("extend"),"%s\n비용: %s %s" % [body,_cost_name(int(next.CurrencyID)),_number(int(next.Cost))])

func _cost_name(currency: int) -> String:
	for member: Dictionary in _runtime().source.currencies[currency].members:
		if int(member.UnitID)==4 and not bool(member.ForGive) and not str(member.get("name","")).is_empty():return str(member.name)
	return "아데나"

func _reset() -> Dictionary:
	if not _context_ready():return _refused()
	var runtime: Object=_runtime()
	if runtime.source.resets.is_empty():return {"ok":false}
	var id: String=str(runtime.source.resets.keys()[0])
	for candidate: String in runtime.source.resets:
		var held: Dictionary=_held(candidate)
		if held.is_empty():continue
		var before: Dictionary={"revision":runtime.state.revision,"receipt":held.owned.receipt.duplicate(true),"remaining":held.owned.remaining}
		return _use_held(held,str(runtime.source.resets[candidate].name)+" 1개로 투자 포인트를 돌려받습니다. 확장 단계는 초기화하지 않습니다.",func() -> Dictionary:return STACK.commit_half_elixir_reset(world(),held.uid,before))
	return _quote(runtime.request("reset",id),str(runtime.source.resets[id].name)+" 1개로 투자 포인트를 돌려받습니다. 확장 단계는 초기화하지 않습니다.")

## 복 용: the original 엘릭서 복용 popup with the held half elixirs.
func _charge() -> Dictionary:
	if not _context_ready():return _refused()
	if _take.is_empty() and _charge_id().is_empty():
		_message("사용할 하프 엘릭서가 없습니다")
		return {"ok":false}
	var opened: Dictionary=_toggle_take()
	return opened if opened.get("ok",false) else _use_dose(_charge_id(),1)

func _take_rows() -> Array:
	var rows: Array=[]
	var runtime: Object=_runtime()
	if not _context_ready():return rows
	var room: int=maxi(0,runtime.capacity(runtime.state,runtime.source)-int(runtime.state.points))
	for id: String in runtime.source.charges:
		var held: Dictionary=_held(id)
		var name: String=str(runtime.source.charges[id].name)
		var count: int=int(held.owned.remaining) if not held.is_empty() else int(world().inventory.get(name,0))
		if count>0:rows.append({"id":int(id),"name":name,"held":count,"all":mini(count,room),"use":func(doses: int) -> Dictionary:return _use_dose(id,doses)})
	return rows

func _use_dose(id: String, count: int) -> Dictionary:
	if id.is_empty() or not _context_ready():return _refused()
	var held: Dictionary=_held(id)
	var result: Dictionary=DOSES.use(world(),held.uid,maxi(1,count)) if not held.is_empty() \
		else _runtime().execute(_runtime().request("charge",id,clampi(count,1,100)))
	_message(str(result.get("message",result.get("reason",""))))
	if result.get("ok",false):
		world()._update_hud()
		hud().refresh_inventory(world().inventory)
	refresh()
	return result

