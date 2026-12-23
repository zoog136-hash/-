extends SceneTree
## 요정 숲·영지 활동 page (opened from ≡ by touch on actual Main with the
## pack), user decision 2026-12-23 (UI audit C+D): the four 가호 choice
## buttons and "가호 선택을 기록합니다." are not shown, and the 영지 퀘스트 rows
## that cannot be played offline ("오프라인 불가") are not listed. The two
## playable travel buttons stay. A saved 가호 choice is kept: a save that
## holds one loads and saves back with the same content523 section.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Content=preload("res://scripts/content523/content523.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const SAVE_JSON=preload("res://scripts/save/save_json.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("FIELD_ACTIVITIES_HIDDEN_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func tap_at(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func page() -> Control:
	return hud.workspace.find_child("Content523Panel",true,false)

func open_page() -> bool:
	var area: Control=Shell.area(hud.original_main_ui_controller._menu_scene,Menu.ALL)
	if not check(area!=null,"≡ menu area"):return false
	await tap_at(center(area))
	await frames(6)
	var tile: Control=hud.workspace.find_child("MenuTile_field_activities523",true,false)
	if not check(tile!=null,"요정 숲·영지 활동 tile"):return false
	var parent:=tile.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(tile)
		parent=parent.get_parent()
	await frames(4)
	await tap_at(center(tile))
	await frames(20)
	return check(page()!=null and str(hud.active_section)=="field_activities523","the tile opens the page")

func texts(node: Node, found: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():return
	if node is Label or node is Button:
		var text: String=str(node.get("text")).strip_edges()
		if not text.is_empty():found.append(text)
	for child: Node in node.get_children():texts(child,found)

func section() -> String:
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return SAVE_JSON.stringify({"v":data.get(Content.SAVE_KEY,{})}) if data is Dictionary else ""

func main() -> void:
	var service: RefCounted=world.content523
	var model: Dictionary=Content.models()
	if not check(model.get("elf",{}).get("ok",false) and model.get("tq",{}).get("ok",false),"the original 요정 숲 and 영지 퀘스트 models"):return
	# A save holding a 가호 choice.
	var chosen: Dictionary=service.choose_blessing(2)
	check(chosen.get("ok",false) and int(service.state.elf.blessing)==2,"a 가호 choice is saved: "+str(chosen))
	check(world._save_game(true)==OK,"saved")
	var before: String=section()
	var held: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(held is Dictionary and int(held.get(Content.SAVE_KEY,{}).get("elf",{}).get("blessing",0))==2,"the save holds the 가호 choice")
	if not await open_page():return
	var shown: Array=[]
	texts(page(),shown)
	evidence["texts"]=shown
	var names: Array=[]
	for button: Node in page().find_children("*","Button",true,false):
		if (button as Control).is_visible_in_tree():names.append(str(button.name))
	check(not names.any(func(name: String) -> bool:return name.begins_with("ElfForest523Blessing_")),"no 가호 choice button: "+str(names))
	check(not shown.any(func(text: String) -> bool:return text.contains("가호 선택을 기록합니다") or text.begins_with("가호 ")),"no 가호 note or button text")
	check(not shown.any(func(text: String) -> bool:return text.contains("오프라인 불가")),"no 오프라인 불가 row")
	var playable: Array=[]
	var offline: int=0
	for id: int in model.tq.order:
		var quest: Dictionary=model.tq.quests[id]
		if quest.box==[0,0,0,0]:continue
		if quest.playable:playable.append("TerritoryQuest523Go_%d" % id)
		else:offline+=1
	var travel: Array=names.filter(func(name: String) -> bool:return name.begins_with("TerritoryQuest523Go_"))
	travel.sort(); playable.sort()
	check(playable.size()==2 and travel==playable,"the two travel buttons stay: %s (expected %s)" % [str(travel),str(playable)])
	check(offline==4,"four offline-only quests are not listed: %d" % offline)
	evidence["travel"]=travel
	evidence["offline_hidden"]=offline
	# Load the saved section back and save again: the same bytes.
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	service.import_state(saved.get(Content.SAVE_KEY,{}))
	check(int(service.state.elf.blessing)==2,"the 가호 choice loads back")
	check(world._save_game(true)==OK and section()==before,"load and save keep the content523 section byte for byte")

func finish(ran: bool) -> void:
	print("FIELD_ACTIVITIES_HIDDEN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the 요정 숲·영지 활동 page on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	await frames(30)
	if not is_instance_valid(hud.original_main_ui_controller) or not Content.models().get("elf",{}).get("ok",false):
		await finish(false)
		return
	await main()
	await finish(true)
