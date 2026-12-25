extends SceneTree
## Original 523 사망 복구 window (source_main_death_window, DeathPenalty_All).
## Synthetic (no original files): the window names the client CSBs, fails
## closed without the pack or without the rule ZIP, lists the tab's unclaimed
## losses newest first and drops expired ones, and the death runtime opens the
## original window first and keeps its panel otherwise.
const DEATH=preload("res://scripts/ui/original_ui/source_main_death_window.gd")
const PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}

class FakeSource extends RefCounted:
	var ready: bool=false

class FakeService extends RefCounted:
	var source:=FakeSource.new()
	var state: Dictionary={"records":[]}
	var clock: int=1000000
	func now() -> int:
		return clock

class World extends RefCounted:
	var inventory: Dictionary={}

## The rules the window asks for, with fixed answers.
class LiveService extends FakeService:
	var world:=World.new()
	var refused: Array=[]
	var recovered: Array=[]
	var free: int=0
	func active_losses(kind: String) -> Array:
		return state.records.filter(func(e: Dictionary) -> bool: return not bool(e[kind+"_claimed"])).map(func(e: Dictionary) -> String: return str(e.id))
	func slot_capacity(_kind: String) -> int:return 5
	func free_remaining() -> int:return free
	func certificate_wallet() -> Dictionary:return {}
	func quote_slot(_kind: String) -> Dictionary:return {"ok":false,"message":"다이아가 부족합니다","cost":50,"amount":1}
	func quote(id: String, kind: String, mode: String) -> Dictionary:
		if mode=="certificate":return {"ok":false,"message":"사용할 수 있는 구호 증서가 없습니다"}
		if id in refused:return {"ok":false,"message":"24시간 이후에는 다이아 복구만 가능합니다" if mode=="adena" else "다이아가 부족합니다"}
		return {"ok":true,"id":id,"kind":kind,"mode":mode,"cost":1000+int(id) if mode=="adena" else int(id),"message":""}
	func recover(request: Dictionary) -> Dictionary:
		recovered.append(request)
		for entry: Dictionary in state.records:
			if str(entry.id)==str(request.id):entry[str(request.kind)+"_claimed"]=true
		return {"ok":true,"message":"복구했습니다"}

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_DEATH_WINDOW_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check(DEATH.ROOT=="UI/FloatingUi/DeathPenalty_All.csb" and DEATH.ROW_EXP=="UI/FloatingUi/DeathPenalty_List_ExpRecovery.csb" and DEATH.ROW_ITEM=="UI/FloatingUi/DeathPenalty_List_ItemRecovery.csb","the window names the client's DeathPenalty members")
	check(DEATH.REQUIRED.has("UI/FloatingUi/DeathPenalty_List_Empty.csb") and DEATH.REQUIRED.has("UI/FloatingUi/DeathPenalty_List_Lock.csb"),"free and expansion rows are the original Empty / Lock rows")
	var pack:=FakePack.new()
	var host:=Node.new()
	var configured: Dictionary=DEATH.new().configure(pack,host)
	check(not configured.get("ok",true) and configured.get("code")=="source_death_window_member_missing","the window fails closed without its CSBs")
	for member: String in DEATH.REQUIRED:pack.manifest.scenes[member]={}
	var window=DEATH.new()
	check(window.configure(pack,host).get("ok",false),"a pack with every member configures")
	var service:=FakeService.new()
	check(window.open(host,service).get("code")=="source_death_window_rules_not_installed","without the rule ZIP the panel keeps the death recovery")
	# Rows: unclaimed, within 72 hours, newest first, items only with a lost item.
	var at: int=service.clock
	service.state.records=[
		{"id":"1","at":at-300000,"exp":10,"exp_claimed":false,"item":{},"item_claimed":true},
		{"id":"2","at":at-90000,"exp":20,"exp_claimed":false,"item":{"id":"p2","physical":{"name":"a"}},"item_claimed":false},
		{"id":"3","at":at-100,"exp":30,"exp_claimed":true,"item":{"id":"p3","physical":{"name":"b"}},"item_claimed":false},
		{"id":"4","at":at-50,"exp":40,"exp_claimed":false,"item":{},"item_claimed":true}]
	window.set("_service",service)
	window.set("_tab","exp")
	var exp_rows: Array=window.call("_rows")
	check(exp_rows.map(func(r: Dictionary) -> String: return str(r.id))==["4","2"],"experience rows: unclaimed, not expired, newest first")
	window.set("_tab","item")
	var item_rows: Array=window.call("_rows")
	check(item_rows.map(func(r: Dictionary) -> String: return str(r.id))==["3","2"],"item rows: only losses with an item")
	check(int(item_rows[1].age)==90000,"a row keeps its age for the 24 / 72 hour windows")
	check(DEATH._number(123567890)=="123,567,890","costs are grouped like the client's text")
	host.free()
	var runtime_text: String=FileAccess.get_file_as_string("res://scripts/death/runtime.gd")
	check(runtime_text.contains("try_open_death_window(self)") and runtime_text.contains("recovery_ui.gd"),"the death runtime opens the original window first and keeps its panel")
	var main_text: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(main_text.contains("func try_open_death_window") and main_text.contains("func close_death_window"),"the original UI controller opens and closes the window")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("close_death_window()"),"closing the workspace closes the original window")
	var text: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_death_window.gd")
	check(text.contains("_service.recover(") and text.contains("_service.expand_slot(") and text.contains("confirm_action"),"recovery and slot expansion run the existing transactions behind the existing confirmation")
	check(not text.contains("Image.create") and not text.contains("draw_rect"),"no picture is drawn")
	# Icon_Exp_<grade>: one step up per DeathPenaltyExpGrade the loss reaches.
	var steps: Array=[10,20,30,40]
	check(DEATH.exp_grade(9,steps)=="Common" and DEATH.exp_grade(10,steps)=="Rare" and DEATH.exp_grade(29,steps)=="Unique" and DEATH.exp_grade(39,steps)=="Legend" and DEATH.exp_grade(40,steps)=="Epic","experience pictures follow the four grade steps")
	check(DEATH.exp_grade(500,[0,0,0,0])=="Common","without the constants a loss keeps the first picture")
	window.set("_currency","adena")
	check(window._refusal({"message":"24시간 이후에는 다이아 복구만 가능합니다"},true)=="아데나로 복구 불가" and window._refusal({"message":"복구 슬롯 대기 중 · 앞선 내역 복구 또는 슬롯 확장"},false)=="복구 슬롯 대기 중","a row's reason is the authored one or the short part of ours")
	var ui: String=OS.get_environment("TWILIGHT_SOURCE_UI")
	if not ui.is_empty():await _installed(ui,OS.get_environment("TWILIGHT_SOURCE_UI_SHA256"))
	print("ORIGINAL_UI_DEATH_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"touched":touched}))
	quit(0 if failures.is_empty() else 1)

var touched: int=0

## The original scenes with real touches: which state of which row shows, and
## that a press keeps every node it does not change.
func _installed(ui: String, sha: String) -> void:
	var pack:=PACK.new()
	if not pack.open(ui,sha).get("ok",false):
		check(false,"the installed UI pack opens")
		return
	root.size=Vector2i(2000,897)
	var hud:=Node.new()
	var stage:=Node2D.new()
	stage.position=Vector2(0,897)
	stage.scale=Vector2.ONE*(897.0/675.0)
	root.add_child(hud)
	root.add_child(stage)
	var window=DEATH.new()
	check(window.configure(pack,hud).get("ok",false),"the installed pack has every member")
	var service:=LiveService.new()
	service.source.ready=true
	var at: int=service.clock
	for index: int in 3:service.state.records.append({"id":str(index+1),"at":at-90000 if index==0 else at-100,"exp":100*(index+1),"exp_claimed":false,"item":{"id":"p","source_id":"","physical":{"name":"검"}} if index==1 else {},"item_claimed":index!=1})
	service.refused=["1"]
	var opened: Dictionary=window.open(stage,service)
	check(opened.get("ok",false) and int(opened.rows)==3 and int(opened.empty_rows)==2 and opened.selected=="3","three losses, two free slots: "+str(opened))
	await process_frame
	var frame: Node2D=window._scene
	check(_states(window)=={"3":"Btn_Pressed","2":"Btn_Normal","1":"Btn_Disabled"},"the picked, a free and a refused row show their own state: "+str(_states(window)))
	check(_shown(window._row_scenes["2"],"Btn_Normal/Img_ExpSlot/Icon_Exp_Common") and not _has(window._row_scenes["2"],"Icon_Exp_Epic"),"an experience row shows its one picture")
	check(_text(window._row_scenes["1"],"Btn_Disabled/Nd_Lock/Label")=="아데나로 복구 불가","an old loss says it cannot be paid with adena")
	var body: Dictionary={"scene":window._scene,"out":window._out}
	var amount: String="Nd_ExpRecoveryList/Nd_MoneyGemChange/Nd_Money/Label_Cost"
	check(_shown(body,amount) and _text(body,amount)=="1,003","the amount beside the currency is the picked loss's cost")
	var row: Node=window._row_scenes["2"].scene
	await _tap(window._row_scenes["2"],"Panel/Btn_Normal")
	check(_states(window)=={"3":"Btn_Normal","2":"Btn_Pressed","1":"Btn_Disabled"} and _text(body,amount)=="1,002","a press picks the row and its cost: "+str(_states(window)))
	check(window._scene==frame and is_instance_valid(row) and window._row_scenes["2"].scene==row,"a press builds nothing again")
	check(_shown(window._row_scenes["2"],DEATH.SELECT_FX),"the picked row carries the original select light")
	await _tap(window._row_scenes["1"],"Panel/Btn_Disabled")
	check(window.last_result.selected=="1" and _states(window)=={"3":"Btn_Normal","2":"Btn_Normal","1":"Btn_Disabled"} and not _shown(body,amount),"a refused row can be picked but shows no cost")
	# Adena came in while the list was open: the next press refills the rows.
	service.refused=[]
	await _tap(window._row_scenes["1"],"Panel/Btn_Disabled")
	check(_states(window)=={"3":"Btn_Normal","2":"Btn_Normal","1":"Btn_Pressed"} and _shown(body,amount),"a row that can be paid by now is free and picked: "+str(_states(window)))
	service.refused=["1"]
	window._fill()
	var texts: Array=window._content.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("source_text") and n.is_visible_in_tree()).map(func(n: Node) -> String:return str(n.get_meta("source_text").original_options.text))
	check("복구 슬롯 +1 · 다이아 50" in texts,"the slot expansion row can be read: "+str(texts))
	await _tap(body,"Nd_ExpRecoveryList/Nd_MoneyGemChange/Btn_MoneyGem")
	check(window.currency()=="gem" and window._scene==frame and _shown(body,"Nd_ExpRecoveryList/Nd_MoneyGemChange/Nd_Gem") and _text(window._row_scenes["1"],"Btn_Disabled/Nd_Lock/Label")=="다이아가 부족합니다","화폐 변경 refills the list with the other currency")
	await _tap(body,"Tab/Btn_ItemRecovery_Off")
	check(window.tab()=="item" and window._scene==frame and window._row_scenes.keys()==["2"] and _shown(body,"DeathPenalty_Tab_ItemRecovery") and not _shown(body,"DeathPenalty_Tab_ExpRecovery"),"the item tab shows in the same window")
	await _tap(body,"Tab/Btn_ExpRecovery_Off")
	await _tap(window._row_scenes["2"],"Panel/Btn_Normal")
	# Without the HUD's confirmation the request runs at once.
	await _tap(body,"Nd_ExpRecoveryList/Menu_Button/Btn_Recovery")
	check(service.recovered.size()==1 and service.recovered[0].mode=="gem" and service.recovered[0].id=="2" and window._row_scenes.keys()==["3","1"] and window._scene==frame,"복구 pays with the shown currency and the row leaves: "+str(service.recovered))
	await _tap(body,"Btn_Close")
	check(not window.is_open(),"the X closes the window")
	stage.queue_free()
	hud.queue_free()

func _node(entry: Dictionary, suffix: String) -> Node:
	var found: Dictionary=DEATH.NamedTree.locate(entry.scene,entry.out,suffix)
	return found.player.source_nodes.get(found.offset) if found.get("ok",false) else null

func _has(entry: Dictionary, suffix: String) -> bool:
	return is_instance_valid(_node(entry,suffix))

func _shown(entry: Dictionary, suffix: String) -> bool:
	var node: Node=_node(entry,suffix)
	return is_instance_valid(node) and (node as CanvasItem).is_visible_in_tree()

func _text(entry: Dictionary, suffix: String) -> String:
	var node: Node=_node(entry,suffix)
	return str(node.get_meta("source_text").original_options.text) if is_instance_valid(node) and node.has_meta("source_text") else ""

func _states(window: RefCounted) -> Dictionary:
	var result: Dictionary={}
	for id: String in window._row_scenes:
		var names: Array=["Btn_Normal","Btn_Pressed","Btn_Disabled"].filter(func(name: String) -> bool: return _shown(window._row_scenes[id],"Panel/"+name))
		result[id]="+".join(names)
	return result

func _tap(entry: Dictionary, suffix: String) -> void:
	var area: Control=_node(entry,suffix).get_meta("source_button")._input_area
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.pressed=pressed
		touch.position=point
		root.push_input(touch,true)
		await process_frame
	await process_frame
	touched+=1
