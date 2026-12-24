extends SceneTree
## The original 523 대장간 window (source_main_forge_window.gd) over the
## existing 대장간 연마 feature (honing523_service). Without arguments (no
## original files): the +N text, a tap chooses a listed weapon, 연마 runs the
## quote -> confirmation -> attempt, the probability button shows the rule's
## chance, 제작 says it has no feature and the menu opens the window. Real
## input: -- --pack=<private original main UI pack directory>: Forge_All
## mounts the weapons (Inventory_Slot_Set lines), the chosen weapon and its
## material rows.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_forge_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class TestWindow extends "res://scripts/ui/original_ui/source_main_forge_window.gd":
	var calls: Array=[]
	var weapons: Array=[{"uid":"w1","label":"+9 진명황의 집행검","ok":true,"reason":"","percent":"33%","honed":false},
		{"uid":"w2","label":"+7 파멸의 대검","ok":false,"reason":"연마 재료가 부족합니다","percent":"","honed":false},
		{"uid":"w3","label":"+8 바람의 검","ok":false,"reason":"이미 연마된 무기입니다","percent":"","honed":true}]
	func candidates() -> Array:
		return weapons
	func quote(uid: String) -> Dictionary:
		calls.append(["quote",uid])
		var rule: Dictionary={"probability":330000,"costs":[{"item_class_id":1001,"amount":2},{"item_class_id":1002,"amount":1}],"epithet":{"name":"태고의"},"damage_percent":5.0}
		return {"ok":uid=="w1","rule":rule,"percent":"33%","reason":"" if uid=="w1" else "연마 재료가 부족합니다"}
	func attempt(uid: String) -> Dictionary:
		calls.append(["attempt",uid])
		return {"ok":true,"success":true,"detail":"대장간 연마 성공"}
	func owned(item_class_id: int) -> int:
		return 4 if item_class_id==1001 else 0
	func item_class(_uid: String) -> int:
		return 0
	func materials() -> Array[int]:
		return [1001,1002]

## The substitutes of a world without recipes, and the window without a scene.
class ChoiceWindow extends "res://scripts/ui/original_ui/source_main_forge_window.gd":
	func _stage() -> Dictionary:
		return {"ok":true}

class ChoiceWorld extends Node:
	var patch523_material_choices: Dictionary={"r":{"2":7},"other":{"1":3}}

class FakeHud extends Node:
	var messages: Array[String]=[]
	var confirmations: Array=[]
	var logs: Array=[]
	func show_message(text: String) -> void:
		messages.append(text)
	func append_log(text: String) -> void:
		logs.append(text)
	func confirm_action(title: String, body: String, action: String, callback: Callable, _maximum: int=0) -> Control:
		confirmations.append([title,body,action])
		callback.call(1)
		return null

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=Node.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	return {"world":world,"hud":hud}

func _run() -> void:
	check(WINDOW.enchant_text("+9 진명황의 집행검")=="+9" and WINDOW.enchant_text("이름")=="","+N of a weapon label")
	var host: Dictionary=_host()
	var window:=TestWindow.new()
	window._hud=weakref(host.hud)
	window._weapons=window.candidates()
	window._pressed(1)
	check(window.selected=="w2" and host.hud.messages[-1]=="연마 재료가 부족합니다","a weapon the service refuses is chosen with its reason")
	window._pressed(1)
	check(window.selected=="","a second tap clears the choice")
	check(not window._hone().get("ok",true) and host.hud.messages[-1]=="연마할 무기를 고르세요","no weapon: nothing runs")
	window._pressed(0)
	window._probability()
	check(host.hud.messages[-1]=="연마 성공 확률은 33% 입니다.","확률 shows the original rule's chance in the original sentence: "+host.hud.messages[-1])
	window._hone()
	check(window.calls[-1]==["attempt","w1"] and host.hud.confirmations[-1][1].contains("성공 확률은 33%") and host.hud.confirmations[-1][1].contains("수식어 '태고의'와 대미지 +5%") and host.hud.messages[-1]=="연마에 성공하였습니다." and host.hud.logs[-1]=="대장간 연마 성공","연마 confirms and runs the attempt: "+str(window.calls.slice(-2)))
	window._craft_missing()
	check(host.hud.messages[-1].contains("제작"),"제작 has no TWILIGHT feature")
	# The right grid: weapons first, then the held 연마 materials (기타), each
	# marked while the chosen weapon takes it.
	window.selected="w1"
	var listed: Array=window._listed(window.quote("w1"))
	check(listed.map(func(row: Dictionary) -> String:return row.key)==["w1","w2","w3","m1001"] and listed[0].mark and listed[3].mark and listed[3].text=="4","the grid lists weapons and held materials and marks what is used: "+str(listed))
	window.bag_tab="etc"
	window._weapons=[]
	check(window._listed({}).map(func(row: Dictionary) -> String:return row.key)==["m1001"],"기타 lists the held materials")
	window.bag_tab="all"
	# Bag tabs: every candidate is a weapon; 소모 / 기타 list nothing and keep the choice.
	window.selected="w1"
	window.bag_tab="consume"
	var spec: Dictionary=window._spec()
	check(window._weapons.is_empty() and window.selected=="w1" and str(window._current().get("uid",""))=="w1","소모 lists no weapon and keeps the chosen one")
	check(spec[WINDOW.P_INV+"Tab/Btn_Consume_On"].visible and spec[WINDOW.P_INV+"Tab/Btn_All_Off"].visible and not spec[WINDOW.P_INV+"Tab/Btn_All_On"].visible,"the current bag tab shows its On state")
	var tabs_bound: bool=true
	for name: String in ["Btn_All","Btn_Equipment","Btn_Consume","Btn_Etc"]:
		var callable: Variant=spec[WINDOW.P_INV+"Tab/"+name+"_Off"].get("activate")
		tabs_bound=tabs_bound and callable is Callable and (callable as Callable).get_method()=="_set_bag_tab"
	check(tabs_bound,"every bag tab's Off button switches the tab")
	window.bag_tab="equip"
	window._spec()
	check(window._weapons.size()==3,"장비 lists every weapon")
	check(window._set_bag_tab("nope").get("code")=="source_forge_window_tab_unknown","an unknown tab is refused")
	# The substitute picked by hand ends with the detail it was picked in.
	var chooser:=ChoiceWorld.new()
	var chooser_hud:=FakeHud.new()
	chooser.add_child(chooser_hud)
	root.add_child(chooser)
	var forge:=ChoiceWindow.new()
	forge._hud=weakref(chooser_hud)
	forge._choose_recipe("r")
	check(chooser.patch523_material_choices=={"other":{"1":3}},"a recipe opened from the list drops its earlier substitute: "+str(chooser.patch523_material_choices))
	chooser.patch523_material_choices["r"]={"2":8}
	forge._choose_recipe("")
	forge._choose_recipe("r")
	check(not chooser.patch523_material_choices.has("r"),"also the same recipe opened again")
	chooser.patch523_material_choices["r"]={"2":8}
	forge.open(root)
	forge._choose_recipe("r")
	check(not chooser.patch523_material_choices.has("r"),"also after the window opened again")
	chooser.queue_free()
	check(WINDOW._material_label({"name":"진명황의 집행검","level":7})=="+7 진명황의 집행검" and WINDOW._material_label({"name":"아데나","level":0})=="아데나","a material names the enchant level it needs")
	check(forge.probability_scene()==null and not forge.close_probability(),"no result: the back key has nothing to close here")
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("[\"forge523\",\"대장간\"]") and renewal.contains("_open_original_feature(\"forge\")"),"the menu opens the original window")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	print("ORIGINAL_UI_FORGE_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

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
	var window:=TestWindow.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent)
	check(opened.get("handled",false) and int(opened.filled.weapons)==3 and int(opened.filled.lines)==WINDOW.LINES,"Forge_All mounts the weapons: "+str(opened).left(300))
	# Only the line with entries is built at once; the empty ones follow.
	var at_once: int=window._lines.size()
	var first_line: Node2D=window._lines[0].scene
	for frame: int in WINDOW.LINES+2:await process_frame
	var places: Array=window._lines.map(func(line: Dictionary) -> float:return line.scene.position.y)
	check(at_once==1 and window._lines.size()==WINDOW.LINES and is_same(window._lines[0].scene,first_line),"the empty grid lines follow in the next frames: %d, %d" % [at_once,window._lines.size()])
	check(range(WINDOW.LINES).all(func(line: int) -> bool:return is_equal_approx(places[line],WINDOW.FIRST_LINE.y+WINDOW.LINE_PITCH*line)),"each at its own place: "+str(places))
	const STORAGE=preload("res://scripts/ui/original_ui/source_main_storage_window.gd")
	check(WINDOW.LINE_PITCH==STORAGE.ROW_PITCH,"the lines have the scroller's pitch")
	# The grid scrolls from its first drag, also before the scroller was needed.
	var lined: Array=window._entries
	window._entries=range(40).map(func(at: int) -> Dictionary:return {"key":str(at),"id":0,"name":"","text":"","mark":false,"weapon":-1})
	check(window._scroller==null and window._fill_inventory(window._scene,window._out).get("ok",false),"nothing touched the grid yet")
	var grid: Node2D=window._grid[0]
	var top: float=grid.position.y
	var down:=InputEventScreenTouch.new();down.pressed=true
	window._grid_input(down)
	var drag:=InputEventScreenDrag.new();drag.relative=Vector2(0,-60)
	window._grid_input(drag)
	check(grid.position.y<top and window._grid_dragged() and window._entry_pressed(0).get("ignored_after_drag",false),"a drag moves the grid and is no tap: %s %s" % [top,grid.position.y])
	window._entries=lined
	window.open(parent)
	var chosen: Dictionary=window._pressed(0)
	check(chosen.get("handled",false) and chosen.filled.selected=="w1" and int(chosen.filled.materials)==2,"the chosen weapon mounts with its material rows: "+str(chosen).left(300))
	var scene: Node2D=window._scene
	window._clear()
	check(window.selected=="" and is_same(window._scene,scene) and not window._fill_target(scene,window._out).has("rows"),"clearing the choice keeps the built window")
	window._pressed(0)
	var shown: Dictionary=window._show_result("w1","+9 진명황의 집행검",true,"태고의\n대미지 +5%")
	check(shown.get("clip")=="Fx_Success" and is_instance_valid(window._result),"a finished 연마 plays the original result clip")
	check(is_same(window.probability_scene(),window._result) and window.close_probability() and window.is_open() and window.probability_scene()==null,"the back key closes the clip and keeps the window")
	window._show_result("w1","+9 진명황의 집행검",false,"태고의\n대미지 +5%")
	window._close_result()
	check(window._result==null,"a touch closes the result")
	window.close()
	await process_frame
	parent.queue_free()
	host.world.queue_free()
