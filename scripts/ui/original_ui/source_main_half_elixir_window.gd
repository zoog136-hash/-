extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 하프 엘릭서 window: Elixir_All (frame, 엘릭서 tab, title,
## close, help) with Elixir_Tab_StatInfo showing its
## Elixir_Tab_StatInfo_Group_Elixir page: 능력치 포인트 (unused points),
## 하프 엘릭서 (used / charged), 확장 횟수, one Elixir_List_Elixir row per
## investable bonus of the selected context (label, invested / cap, value,
## point cost, Max) and the original 복 용 / 확 장 / 능력치 초기화 buttons.
## Every action is the existing world.half_elixir request -> confirmation ->
## execute (scripts/growth/half_elixir_view.gd), so revision/nonce checks,
## costs and saves stay there. The context picker and the 523 ZIP install
## stay in the TWILIGHT view: without a chosen context the window does not
## open. Not connected: 엘릭서 제조 (Elixir_Tab_Recipe), the 스탯 group,
## 엘릭서 현황 and per-row withdrawal (Btn_Down; the runtime only resets).
const ROOT="UI/Elixir/Elixir_All.csb"
const ROW="UI/Elixir/Elixir_List_Elixir.csb"
const TAB="UI/Elixir/Elixir_List_Button.csb"
const G="Elixir_Tab_StatInfo/Nd_StatInfo_Group/Elixir_Tab_StatInfo_Group_Elixir/"

func required_members() -> Array[String]:
	return [ROOT,ROW,TAB]

func _root_member() -> String:
	return ROOT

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

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var source: Object=runtime.source
	var state: Dictionary=runtime.state
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_TopMenu/Label_Title"]={"role":"source_text","text":"하프 엘릭서"}
	spec["Btn_Help"]={"activate":Callable(self,"_help")}
	spec["Nd_Tab/Btn_Elixir_On"]={"visible":true}
	spec["Nd_Tab/Btn_Elixir_Off"]={"visible":false}
	spec["Nd_Tab/Btn_ElixirProduction_On"]={"visible":false}
	spec["Nd_Tab/Btn_ElixirProduction_Off"]=production_tab(world())
	spec["Nd_Info_Set"]={"visible":false}
	spec["Elixir_Tab_Recipe"]={"exclude":true}
	spec["Elixir_Popup_ItemSet"]={"exclude":true}
	spec["Elixir_Tab_StatInfo_Group_Stat"]={"visible":false}
	var used: int=runtime.points_used()
	var points: int=int(state.points)
	spec[G+"Nd_ElixirInfo/Nd_Etc/Text_Point_Value"]={"role":"source_text","text":str(points-used)}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Text_Elixir_Value"]={"role":"source_text","text":"%d / %d" % [used,points]}
	var extended: bool=int(state.extension)>0
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_PointExtand/Nd_Extand_On"]={"visible":extended}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_PointExtand/Nd_Extand_Off"]={"visible":not extended}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_PointExtand/Nd_Extand_On/Text_Bonus_Value_0_0"]={"role":"source_text","text":str(int(state.extension))}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_PointExtand/Nd_Extand_Off/Text_Bonus_Value_0"]={"role":"source_text","text":str(int(state.extension))}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_ElixirExtand/Nd_Extand_On"]={"visible":extended}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_ElixirExtand/Nd_Extand_Off"]={"visible":not extended}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_ElixirExtand/Nd_Extand_On/Text_Elixir_Value_0"]={"role":"source_text","text":"%d / %d" % [int(state.extension),source.costs.size()]}
	spec[G+"Nd_ElixirInfo/Nd_Etc/Nd_ElixirExtand/Nd_Extand_Off/Text_Elixir_Value_0_0"]={"role":"source_text","text":"%d / %d" % [int(state.extension),source.costs.size()]}
	var next: Dictionary=source.costs.get(int(state.extension),{})
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand"]={"activate":Callable(self,"_extend"),"displaystate":not next.is_empty()}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand/Normal"]={"visible":not next.is_empty()}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Extand/Disabled"]={"visible":next.is_empty()}
	var can_reset: bool=not source.resets.is_empty() and used>0
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset"]={"activate":Callable(self,"_reset"),"displaystate":can_reset}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset/Normal"]={"visible":can_reset}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Reset/Disabled"]={"visible":not can_reset}
	spec[G+"Nd_ElixirInfo/Btn_Elixir_Decision"]={"visible":false}
	var charge: String=_charge_id()
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus"]={"activate":Callable(self,"_charge"),"displaystate":not charge.is_empty()}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Normal"]={"visible":not charge.is_empty()}
	spec[G+"Nd_Amount_Elixir/Nd_Item_1/BTN_Plus/Disable"]={"visible":charge.is_empty()}
	return spec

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
		if is_open():_stage())
	return {"ok":true,"quoted":"held","uid":held.uid}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var source: Object=runtime.source
	var state: Dictionary=runtime.state
	# The original tab list: 스 탯 (source_main_stat_window.gd) and this page.
	var tabs: Dictionary=_fill_list(root,out,"Elixir_Tab_StatInfo/Nd_Tab/ListView_Elixir",[
		{"member":TAB,"spec":{"Panel/Btn_Normal":{"activate":Callable(self,"_route").bind("open_stat_distribution")},"Panel/Btn_Pressed":{"visible":false}}},
		{"member":TAB,"spec":{"Panel/Btn_Normal":{"visible":false},"Panel/Btn_Pressed":{"visible":true,"activate":Callable(self,"_ignore")},
		"Btn_Pressed/Label_Pressed":{"role":"source_text","text":"하프 엘릭서"}}}])
	if not tabs.get("ok",false):return tabs
	var selected: Dictionary=source.profile(state.context)
	var ids: Array=selected.keys()
	ids.sort_custom(func(a: String,b: String) -> bool:return int(a)<int(b))
	var left: Array=[]
	var right: Array=[]
	for index: int in range(ids.size()):
		var id: String=ids[index]
		var rule: Dictionary=selected[id]
		var count: int=int(state.allocations.get(id,0))
		var cost: int=int(rule.raw.Cost)
		var cap: int=int(source.cap(id,int(state.extension)))
		var effect: Dictionary=source.effect(id,1)
		var target: String=" · "+preload("res://scripts/growth/half_elixir_view.gd").target_label(str(rule.target)) if not str(rule.target).is_empty() else ""
		var row: Dictionary={"member":ROW,"spec":{"Panel_ElixirInfo/Text_Title":{"role":"source_text","text":str(rule.label)+target},
			"Panel_ElixirInfo/Text_Title_Value":{"role":"source_text","text":"%d/%d" % [count*cost,cap]},
			"Panel_ElixirInfo/Text_Title_ExtendValue":{"role":"source_text","text":"+"+str(effect.get("value",""))},
			"Panel_ElixirInfo/Text_Title_Max":{"visible":count*cost>=cap},
			"Panel_ElixirInfo/Text_Point_Value":{"role":"source_text","text":str(cost)},
			"Panel_ElixirInfo/Btn_Down":{"visible":false},
			"Panel_ElixirInfo/Btn_Up":{"activate":Callable(self,"_invest").bind(id,"%s%s · +%s · 비용 %d" % [str(rule.label),target,str(effect.get("value","")),cost])}}}
		if index%2==0:left.append(row)
		else:right.append(row)
	for pair: Array in [["ListView_StatInfo_Left",left],["ListView_StatInfo_Right",right]]:
		var listed: Dictionary=_fill_list(root,out,G+"Nd_ElixirInfo/"+str(pair[0]),pair[1])
		if not listed.get("ok",false):return listed
	return {"ok":true,"rows":ids.size(),"points":int(state.points),"used":runtime.points_used(),"extension":int(state.extension),"context":str(state.context)}

func _quote(command: Dictionary, description: String) -> Dictionary:
	if command.is_empty() or not command.get("ok",true):
		_message(str(command.get("message","요청할 수 없습니다")))
		return {"ok":false}
	var runtime: Object=_runtime()
	FeatureReview.request(hud(),"하프 엘릭서",description,"확인",func(_count: int) -> void:
		var outcome: Dictionary=runtime.execute(command)
		_message(str(outcome.get("message","")))
		if is_open():_stage())
	return {"ok":true,"quoted":str(command.get("action",""))}

func _invest(id: String, label: String) -> Dictionary:
	if not _context_ready():return _refused()
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return _quote(_runtime().request("invest",id),label+"\n미사용 포인트를 차감하고 능력치 1회분을 투자합니다.")

func _extend() -> Dictionary:
	if not _context_ready():return _refused()
	var runtime: Object=_runtime()
	var next: Dictionary=runtime.source.costs.get(int(runtime.state.extension),{})
	if next.is_empty():
		_message("원문 비용표의 마지막 확장 단계입니다")
		return {"ok":false}
	return _quote(runtime.request("extend"),"확장 %d → %d · 비용 %d · 자체 확률 %.2f%%" % [int(runtime.state.extension),int(next.AfterExtendPoint),int(next.Cost),100.0*float(next.Probability)/float(runtime.policy.probability_divisor)])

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

func _charge() -> Dictionary:
	if not _context_ready():return _refused()
	var id: String=_charge_id()
	if id.is_empty():
		_message("사용할 하프 엘릭서가 없습니다")
		return {"ok":false}
	var runtime: Object=_runtime()
	var held: Dictionary=_held(id)
	if not held.is_empty():
		return _use_held(held,"%s 1개를 소모해 사용 포인트를 충전합니다." % str(runtime.source.charges[id].name),func() -> Dictionary:return STACK.try_use(world(),held.name,held.uid))
	return _quote(runtime.request("charge",id),"%s 1개를 소모해 사용 포인트를 충전합니다." % str(runtime.source.charges[id].name))

## --- 엘릭서 제조 tab ---------------------------------------------------
## The original ElixirCraft rows name the ItemCraft recipes the 제조 tab
## lists (by Priority). The tab opens the existing original production
## window focused on the first such recipe the world's crafting owns; the
## Elixir_Tab_Recipe page itself stays unbuilt (its materials and craft
## transaction are the production window's).
const SOURCE_ROWS=preload("res://scripts/resources/current523_definition_rows.gd")

static func elixir_recipe_ids(owner: Object) -> Array[String]:
	var found: Array[String]=[]
	var crafting: Variant=owner.get("crafting") if owner!=null else null
	var recipes: Variant=crafting.get("recipes") if crafting is Object else null
	if not recipes is Dictionary:return found
	var rows: Array[Dictionary]=SOURCE_ROWS.rows("ElixirCraft")
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.get("Priority",0))<int(b.get("Priority",0)))
	for row: Dictionary in rows:
		for recipe_id: Variant in recipes:
			var recipe: Variant=recipes[recipe_id]
			if recipe is Dictionary and int(recipe.get("source_craft_id",-1))==int(row.get("ItemCraftID",0)) and not found.has(str(recipe_id)):found.append(str(recipe_id))
	return found

## The Off tab is shown (and tappable) only when an elixir recipe exists.
func production_tab(owner: Object) -> Dictionary:
	return {"visible":not elixir_recipe_ids(owner).is_empty(),"activate":Callable(self,"_production_requested")}

func _production_requested() -> Dictionary:
	var ids: Array[String]=elixir_recipe_ids(world())
	var host: Object=hud()
	if ids.is_empty() or host==null or not host.has_method("open_crafting"):
		_message("엘릭서 제조식을 찾을 수 없습니다")
		return {"ok":false}
	close()
	host.call("open_crafting",ids[0])
	return {"ok":true,"recipe_id":ids[0],"recipes":ids}

func _help() -> Dictionary:
	var shown: Dictionary=_open_help(HelpBox.ELIXIR)
	# TWILIGHT's own rules beside the original help text.
	_message("하프 엘릭서: 복용으로 포인트를 충전하고 능력치에 투자합니다 · 확률 분모와 실패 차감은 TWILIGHT 자체 설정")
	return {"ok":true,"original_help":shown.get("handled",false)}
