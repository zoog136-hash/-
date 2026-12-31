extends SceneTree
## The original 523 선택 보상 window (source_main_reward_select_window.gd)
## over the existing reward choice dialog (patch523_reward_choice.gd).
## Without arguments (no original files): the reward names, 보상 받기 needs a
## chosen row and claims it through the dialog, a refused claim keeps the
## window, 취소 frees the dialog (the box is kept), and the dialog opens the
## window. Real input: -- --pack=<private original main UI pack directory>:
## RewardSelectBoxScene mounts the box slot and one Common_Slot per reward.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_reward_select_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeDialog extends Node:
	var claims: Array=[]
	var accept: bool=false
	func original_rows() -> Array:
		return [{"entity_id":11,"item_class_id":0,"name":"가","amount":1,"blessing":2,"enchant":0},
			{"entity_id":12,"item_class_id":0,"name":"나","amount":3,"blessing":1,"enchant":7}]
	func box_info() -> Dictionary:
		return {"name":"선택 상자","item_class_id":0}
	func claim_entity(entity_id: int) -> bool:
		claims.append(entity_id)
		return accept

class FakeHud extends Node:
	var messages: Array[String]=[]
	func show_message(text: String) -> void:
		messages.append(text)

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=Node.new()
	var hud:=FakeHud.new()
	var dialog:=FakeDialog.new()
	world.add_child(hud)
	hud.add_child(dialog)
	root.add_child(world)
	return {"world":world,"hud":hud,"dialog":dialog}

func _run() -> void:
	check([WINDOW.slot_number({"amount":1,"enchant":7}),WINDOW.slot_number({"amount":3,"enchant":7}),WINDOW.slot_number({"amount":1,"enchant":0}),WINDOW.slot_number({"amount":1})]==["+7","3","",""],"a slot shows an amount, else a single item's +N")
	var rows: Array=FakeDialog.new().original_rows()
	check(WINDOW.reward_name(rows[0])=="축복받은 가 ×1" and WINDOW.reward_name(rows[1])=="+7 나 ×3","reward names")
	var host: Dictionary=_host()
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	window._dialog=weakref(host.dialog)
	window._rows=rows
	check(not window._confirm().get("ok",true) and host.dialog.claims.is_empty(),"보상 받기 needs a chosen row")
	var notices: int=host.hud.messages.size()
	window._choose(1)
	# The window's own Nd_Amount/Label_Num names the choice; no HUD notice
	# (it lay over 취소/보상 받기, user 523.1335).
	check(window.chosen==1 and host.hud.messages.size()==notices and window._spec()[WINDOW.P+"Nd_Amount/Label_Num"].text=="+7 나 ×3","a tap chooses the reward and names it on Label_Num, without a HUD notice")
	check(not window._confirm().get("ok",true) and host.dialog.claims==[12],"a refused claim keeps the box and the window")
	host.dialog.accept=true
	check(window._confirm().get("claimed",false) and host.dialog.claims==[12,12],"보상 받기 claims through the dialog")
	_count_row(rows)
	window._cancel()
	await process_frame
	check(not is_instance_valid(host.dialog),"취소 frees the dialog (the box stays)")
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/patch523_reward_choice.gd")
	check(source.contains("try_open_feature_window(\"reward_select\",[self])") and source.contains("func claim_entity("),"the reward choice dialog opens the original window")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	print("ORIGINAL_UI_REWARD_SELECT_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

class OwnerWorld extends Node:
	var inventory: Dictionary={}

class StackDialog extends FakeDialog:
	var counts: Array=[]
	func maximum_openings() -> int: return 12
	func claim_entity(entity_id: int, count: int=0) -> bool:
		counts.append([entity_id,count])
		return true

## Nd_Amount: how many boxes 모두 확인 (N) opens with the chosen reward.
func _count_row(rows: Array) -> void:
	var window=WINDOW.new()
	var dialog:=StackDialog.new()
	window._dialog=weakref(dialog)
	window._rows=rows
	var spec: Dictionary=window._spec()
	check(spec[WINDOW.P+"Bg/Label_Title"].text=="선택 상자" and spec[WINDOW.P+"Nd_Amount/Label_SubTitle"].text=="아이템 수량 선택" and spec[WINDOW.P+"Nd_Amount/Label_Num"].text=="보유 수량 : 12" and spec[WINDOW.P+"Btn_OK/Normal/Label"].text=="모두 확인 (1)","the box names the window; the quantity row has the client's own texts before a choice")
	var seen: Array=[]
	for name: String in ["Btn_1","Btn_10","Btn_10","Btn_Reset","Btn_Max"]:
		window._amount_tapped(name)
		seen.append(window.count)
	check(seen==[2,12,12,1,12],"+1, +10 (capped), 초기화, Max: "+str(seen))
	window.chosen=0
	check(window._confirm().get("claimed",false) and dialog.counts==[[11,12]],"모두 확인 claims the reward for the chosen count: "+str(dialog.counts))
	window._dialog=weakref(FakeDialog.new())
	check(not window._spec()[WINDOW.P+"Nd_Amount/Btn_1"].displaystate and window._amount_tapped("Btn_1").count==window.count,"a single box: the quantity buttons are drawn disabled")
	var one_at_a_time=load("res://scripts/ui/patch523_reward_choice.gd").new()
	var owner:=OwnerWorld.new()
	owner.inventory={"묶음 선택 상자":7}
	one_at_a_time.configure_owned(owner,"묶음 선택 상자",{"choices":[{"entity_id":1}]})
	window._dialog=weakref(one_at_a_time)
	window.chosen=-1
	check(one_at_a_time.maximum_openings()==1 and window._spec()[WINDOW.P+"Nd_Amount/Label_Num"].text=="보유 수량 : 7","a box opened one at a time still shows how many are owned")
	one_at_a_time.free()
	owner.free()

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent,host.dialog)
	check(opened.get("handled",false) and int(opened.filled.rows)==2,"RewardSelectBoxScene mounts the rewards: "+str(opened).left(300))
	var chosen: Dictionary=window._choose(0)
	check(chosen.get("handled",false) and int(chosen.chosen)==0 and chosen.get("in_place",false) and window.builds==1,"a tap marks the reward in place (no rebuild): "+str(chosen).left(200))
	check(window._marks[0][0].source_nodes.get(window._marks[0][1]).visible and not window._marks[1][0].source_nodes.get(window._marks[1][1]).visible,"only the chosen row carries Sp_Select")
	_check_single_name(window,parent,"축복받은 가 ×1")
	window._choose(1)
	check(window.chosen==1 and window.builds==1 and window._marks[1][0].source_nodes.get(window._marks[1][1]).visible and not window._marks[0][0].source_nodes.get(window._marks[0][1]).visible,"another tap moves the mark")
	_check_single_name(window,parent,"+7 나 ×3")
	host.dialog.accept=true
	check(window._confirm().get("claimed",false) and host.dialog.claims==[12],"보상 받기 claims the marked row")
	host.dialog.queue_free()
	await process_frame
	check(not window.is_open(),"the window closes with its dialog")
	parent.queue_free()
	host.world.queue_free()

## 523.1316: the chosen reward's name is drawn once, on the original
## Nd_Amount/Label_Num line; nothing TWILIGHT adds repeats it above the slots.
func _check_single_name(window: Object, parent: Node, text: String) -> void:
	var label: Node=window._labels[0][0].source_nodes.get(window._labels[0][1])
	var line: Node2D=label.get_meta("source_text") if is_instance_valid(label) and label.has_meta("source_text") else null
	check(is_instance_valid(line) and line.original_options.text==text,"Nd_Amount/Label_Num names the chosen reward: "+(str(line.original_options.get("text")) if is_instance_valid(line) else "missing"))
	check(parent.find_children("ChosenRewardName","",true,false).is_empty(),"no second name tag above the slot row")
