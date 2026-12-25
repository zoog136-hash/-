extends SceneTree
## The 지배석 합성 tab's stone inventory (source_main_domination_stone_window).
## Without arguments (no original files): the inventory tabs follow the
## tower of each stone's group, tapping registers / removes a stone under the
## 일괄 등록 rules. Real input: -- --pack=<private original main UI
## pack directory>: the panel mounts with Inventory_Slot_Set lines.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_domination_stone_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const EXTENDED_PACK=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
var failures: Array[String]=[]
var checks: int=0

## The window on a phone without the add-on that carries the 분해 tab.
class AddonWindow extends "res://scripts/ui/original_ui/source_main_domination_stone_window.gd":
	var addon_missing: bool=false
	func _dismantle_pack() -> bool:
		return false if addon_missing else super._dismantle_pack()

class FakeRuntime extends RefCounted:
	var save_blocked: bool=false
	var stones: Array[Dictionary]=[]
	func contract() -> Dictionary:
		return {"groups":{3:{"id":3,"tower_contents_id":1053},103:{"id":103,"tower_contents_id":1063},143:{"id":143,"tower_contents_id":1073}},
			"towers":{3:{"id":3,"contents_id":1053,"name":"오만의 탑"},13:{"id":13,"contents_id":1063,"name":"신념의 탑"},23:{"id":23,"contents_id":1073,"name":"지배의 탑"}}}
	func bag_stones() -> Array[Dictionary]:
		return stones
	func merge_quote(_ids: Array) -> Dictionary:
		return {"ok":false,"error":"x"}
	func merge_cost() -> int:
		return 1000000
	func _record_of(_id: String) -> Dictionary:
		return {}
	func active_set() -> Dictionary:
		return {"active":false,"equipped":0}
	func slot(_index: int) -> Dictionary:
		return {}
	func slot_unlocked(_index: int) -> bool:
		return true
	func slot_count() -> int:
		return 3
	var equipped: Array=[]
	func equip(id: String, index: int) -> Dictionary:
		equipped=[id,index]
		return {"ok":true}

class FakeWorld extends Node:
	var domination_stones: RefCounted

class FakeHud extends Node:
	var messages: Array[String]=[]
	func show_message(text: String) -> void:
		messages.append(text)

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

static func _stone(id: String, group: int, locked: bool=false, price: int=1) -> Dictionary:
	return {"instance_id":id,"record":{"name":"stone "+id},"info":{"group":group,"grade":3,"merge_price":price},"locked":locked}

func _run() -> void:
	var runtime:=FakeRuntime.new()
	runtime.stones=[_stone("1",3),_stone("2",103),_stone("3",143),_stone("4",3,true),_stone("5",3,false,0),_stone("6",3),_stone("7",3),_stone("8",3)]
	var window=WINDOW.new()
	window._inventory_tab="Btn_All"
	check(window._inventory_rows(runtime).size()==8,"전체 lists every bag stone")
	window._inventory_tab="Btn_Oman"
	check(window._inventory_rows(runtime).map(func(s: Dictionary) -> String: return s.instance_id)==["1","4","5","6","7","8"],"오만 lists the 오만의 탑 groups")
	window._inventory_tab="Btn_Faith"
	check(window._inventory_rows(runtime).map(func(s: Dictionary) -> String: return s.instance_id)==["2"],"신념 lists the 신념의 탑 groups")
	window._inventory_tab="Btn_Control"
	check(window._inventory_rows(runtime).map(func(s: Dictionary) -> String: return s.instance_id)==["3"],"지배 lists the 지배의 탑 groups")
	# Registration rules (the window restages after each tap; no host here).
	window._tab="fusion"
	window._inventory_tab="Btn_All"
	window._inventory_stones=window._inventory_rows(runtime)
	# The odds popup: the grade draw times the kind draw, the same kind first.
	var odds: Array=WINDOW.chances({"output_item":{"1:3":31,"1:4":41,"2:3":32,"2:4":42}},{"grades":[[3,900000],[4,100000]],"base_groups":[[1,250000],[2,750000]],"same_group":1,"same_group_probability_raw":200000})
	check(odds.map(func(row: Array) -> int:return row[0])==[41,42,31,32] and is_equal_approx(odds[0][1],4.0) and is_equal_approx(odds[2][1],36.0) and is_equal_approx(odds.reduce(func(sum: float,row: Array) -> float:return sum+row[1],0.0),100.0),"the odds list every stone, highest grade first, and add up to 100: "+str(odds))
	var hud:=FakeHud.new()
	window._hud=weakref(hud)
	check(window._inventory_pressed(0).get("registered","")=="1" and window._fusion==["1"],"a tap registers the stone")
	check(window._inventory_pressed(0).get("removed","")=="1" and window._fusion.is_empty(),"a second tap removes it")
	check(not window._inventory_pressed(3).get("ok",true) and window._fusion.is_empty(),"a locked stone is refused")
	check(not window._inventory_pressed(4).get("ok",true),"a stone without a merge price is refused")
	for index: int in [0,1,2,5,6]:window._inventory_pressed(index)
	check(window._fusion.size()==5 and not window._inventory_pressed(7).get("ok",true),"the FusionBox holds five")
	check(window._inventory_pressed(99).get("empty_slot",false),"an empty slot does nothing")
	# The merge result's Roulette slot opens that stone's item information.
	check(window._result_info().get("code","")=="domination_no_result","the Roulette slot does nothing before a merge")
	window._result={"ok":true,"item_class_id":77,"name":"stone","grade":3}
	var roulette: Dictionary=window._fusion_spec(runtime).get(WINDOW.P_FUSION+"DominationStone_Fusion_Roulette/Nd_Slot/Panel_Mask/Nd_Roulette/Common_Slot_0/Btn",{})
	var bound: Variant=roulette.get("activate")
	check(bound is Callable and (bound as Callable).get_method()=="_result_info","the Roulette result slot is bound to its item information")
	check(window._result_info().get("code","")=="reward_item_popup_unavailable","the result slot asks the original item popup for ItemClass 77")
	window._result={}
	hud.free()
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_DOMINATION_INVENTORY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var hud:=FakeHud.new()
	root.add_child(hud)
	var world:=FakeWorld.new()
	var runtime:=FakeRuntime.new()
	for index: int in range(6):runtime.stones.append(_stone(str(index+1),3 if index<4 else 103))
	world.domination_stones=runtime
	root.add_child(world)
	var parent:=Node2D.new()
	root.add_child(parent)
	var window:=AddonWindow.new()
	check(window.configure(pack,hud).get("ok",false),"window configures")
	window._tab="fusion"
	var opened: Dictionary=window.open(parent,world)
	var inventory: Dictionary=opened.get("filled",{}).get("inventory",{})
	check(opened.get("handled",false) and inventory.get("mounted",false) and int(inventory.get("lines",0))==WINDOW.INVENTORY_LINES and int(inventory.get("stones",0))==6,"the fusion tab mounts the stone inventory: "+str(inventory))
	var built: Node2D=window._scene
	var registered: Dictionary=window._inventory_pressed(1)
	check(registered.get("registered","")=="2" and window.last_result.get("filled",{}).get("registered",0)==1,"a tapped stone joins the FusionBox: "+str(registered))
	var mark: Dictionary=window._locate(window._lines[0].scene,window._lines[0].out,"Nd_Slot/Slot_2/Sp_Select")
	check(is_same(window._scene,built) and mark.player.source_nodes[mark.offset].visible,"the press marks the stone in the built window")
	window._select_inventory_tab("Btn_Faith")
	check(int(window.last_result.get("filled",{}).get("inventory",{}).get("stones",-1))==2,"the 신념 tab lists its stones")
	window.addon_missing=true
	var refused: Dictionary=window._dismantle()
	check(refused.get("error")=="domination_dismantle_pack_missing" and window._tab=="fusion" and window._fusion==["2"],"an older UI pack retains the open fusion screen and registration")
	window.addon_missing=false
	# The add-on (ui_icons/extra_scenes) brings the original 분해 tab.
	var carried: bool=not EXTENDED_PACK._extra_file(WINDOW.TAB_DISMANTLE,WINDOW.DISMANTLE_FILES[WINDOW.TAB_DISMANTLE]).is_empty()
	var dismantle: Dictionary=window._dismantle()
	if carried or pack.manifest.scenes.has(WINDOW.TAB_DISMANTLE):
		check(dismantle.get("ok",false) and window._tab=="dismantle" and window._fusion.is_empty() and int(window.last_result.get("filled",{}).get("inventory",{}).get("stones",-1))==2,"the installed 분해 tab opens on the same stones and drops the fusion registration: "+str(dismantle))
	else:
		check(dismantle.get("error")=="domination_dismantle_pack_missing" and window._tab=="fusion","without the add-on the fusion screen stays")
	# 지배석: a stone slot opens the inventory; the tapped stone goes there.
	window._inventory_tab="Btn_All"
	window._select_tab("power")
	check(window._lines.is_empty() and window._choosing==-1,"the 지배석 tab opens on the effects")
	window._stone_tapped(1)
	check(window._choosing==1 and window._lines.size()==WINDOW.INVENTORY_LINES and window._inventory_stones.size()==6,"a stone slot opens the stone inventory")
	window._inventory_pressed(2)
	check(runtime.equipped==["3",1] and window._choosing==-1 and window._lines.is_empty(),"the tapped stone goes into that slot: "+str(runtime.equipped))
	window._stone_tapped(0)
	window._stone_tapped(0)
	check(window._choosing==-1,"a second tap on the slot closes the inventory")
	window.close()
	await process_frame
	parent.queue_free()
	world.queue_free()
	hud.queue_free()
