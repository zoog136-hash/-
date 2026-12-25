extends SceneTree
## The original 요정 숲 방어전 page (source_main_elf_defense_window.gd) on
## actual Main with the pack, opened by real taps: ≡ -> 요정 숲·영지 활동 ->
## 요정 숲 방어전 입장·보상. The page shows the six entry cards, one win reward
## in the authored quest row, TWILIGHT's rules in Label_Notice and, behind
## Btn_Reward, the twelve win rewards; what this game has no function for is
## not mounted. Refusals, entry and claims are content523's: the saved state,
## the bag and the adena after a tap equal those after the same direct call.
## The back key closes the item popup, the rewards, the page, 요정 숲·영지
## 활동 and the menu in that order. Fixtures (not original values): level,
## adena, wins, this week's wins and claimed rewards.
## With a display (GL 2000x897 and 1280x720) also: every card, claim and page
## button is on screen, apart from the others, and no developer or return
## button of the field shows over the page. --shot-dir= writes captures.
## Pack-free: which reward the quest row shows.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Content=preload("res://scripts/content523/content523.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_elf_defense_window.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const BACK=preload("res://scripts/ui/back_key.gd")
const SAVE_JSON=preload("res://scripts/save/save_json.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var completed: bool=false
var world: Node
var hud: Node
var service: RefCounted
var controller: Node
var shots: String=""

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ELF_DEFENSE_PAGE_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func headless() -> bool:
	return DisplayServer.get_name()=="headless"

func tap_at(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)

func shot(name: String) -> void:
	if shots.is_empty() or headless():return
	await frames(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name+".png"))

func pack_free() -> void:
	var rows: Array=[]
	for no: int in range(1,13):rows.append({"win_no":no,"reached":false,"claimed":false})
	var payable:=func(row: Dictionary) -> bool:return int(row.win_no)!=12
	var shown:=func() -> int:return int(WINDOW.shown_reward(rows,payable).get("win_no",0))
	check(shown.call()==1,"no win: the first reward")
	rows[0].reached=true;rows[1].reached=true
	check(shown.call()==1,"two reached: the first to claim")
	rows[0].claimed=true
	check(shown.call()==2,"after a claim: the next one to claim")
	rows[1].claimed=true
	check(shown.call()==3,"nothing to claim: the first not claimed yet")
	for row: Dictionary in rows:row.reached=true;row.claimed=int(row.win_no)<11
	check(shown.call()==11,"the refused reward waits behind a receivable one")
	rows[10].claimed=true
	check(shown.call()==12,"only the refused reward is left")
	rows[11].claimed=true
	check(shown.call()==12,"all claimed: the last one")
	check(WINDOW.shown_reward([],payable).is_empty(),"no rows, no row")

func page() -> Control:
	return hud.workspace.find_child("Content523Panel",true,false)

func window() -> RefCounted:
	return controller.feature_window("elf_defense")

func is_page_open() -> bool:
	return window()!=null and window().is_open()

## The input area of the page's button at `suffix`.
func area(suffix: String) -> Control:
	var found: Dictionary=window()._locate(window()._scene,window()._out,suffix)
	return Shell.area(found.player,found.offset) if found.get("ok",false) else null

func label(suffix: String) -> String:
	var found: Dictionary=window()._locate(window()._scene,window()._out,suffix)
	return str(found.player.source_nodes[found.offset].get_meta("source_text").original_options.get("text","")) if found.get("ok",false) else ""

func content() -> Node2D:
	return window()._content

func cards() -> Array:
	var list: Node=content().find_child("ElfForest523Cards",true,false)
	return list.get_children() if list!=null else []

func reward_rows() -> Array:
	var list: Node=content().find_child("ElfForest523Rewards",true,false)
	return list.get_children() if list!=null else []

func quest_cell() -> Control:
	for child: Node in content().get_children():
		if str(child.name).begins_with("ElfForest523Reward_"):return child
	return null

func open_page() -> bool:
	await tap_at(center(Shell.area(controller._menu_scene,Menu.ALL)))
	await frames(6)
	var tile: Control=hud.workspace.find_child("MenuTile_field_activities523",true,false)
	if not check(tile!=null,"요정 숲·영지 활동 tile"):return false
	hud.menu_scroll_view.ensure_control_visible(tile)
	await frames(4)
	await tap_at(center(tile))
	await frames(20)
	return check(page()!=null and str(hud.active_section)=="field_activities523","the tile opens 요정 숲·영지 활동")

func open_original() -> bool:
	var entry: Control=page().find_child("ElfForest523Open",true,false)
	if not check(entry!=null,"the entry button"):return false
	(hud.workspace.find_child("Content523Scroll",true,false) as ScrollContainer).ensure_control_visible(entry)
	await frames(4)
	# Headless, 요정 숲·영지 활동 has no real layout: the button itself.
	if headless():(entry as Button).pressed.emit()
	else:await tap_at(center(entry))
	await frames(10)
	return check(is_page_open() and not hud.workspace.visible,"the button opens the original page over it")

func section() -> String:
	return SAVE_JSON.stringify({"v":service.state})

func holdings() -> String:
	return SAVE_JSON.stringify({"state":service.state,"inventory":world.inventory,"gold":int(world.gold)})

func fixture(wins: int, week_wins: int, claimed: Array) -> void:
	var next: Dictionary=service._weekly(service.state.duplicate(true))
	next.elf.wins=wins;next.elf.week_wins=week_wins;next.elf.claimed=claimed;next.elf.run={}
	service.state=next
	if page()!=null:page().refresh()
	if is_page_open():window().refresh()

func texts(node: Node, found: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():return
	if node is Label or node is Button:
		var text: String=str(node.get("text")).strip_edges()
		if not text.is_empty():found.append(text)
	for child: Node in node.get_children():texts(child,found)

func usage() -> Dictionary:
	return {"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"static_kb":int(Performance.get_monitor(Performance.MEMORY_STATIC)/1024.0),"texture_kb":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1024.0)}

## Nodes outside the field: its people and ground blocks keep arriving while the
## page is open and closed. Nodes in no tree are counted too.
func screen_nodes() -> int:
	return subtree(root)-subtree(world)+subtree(hud)+int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func subtree(node: Node) -> int:
	var count: int=1
	for child: Node in node.get_children():count+=subtree(child)
	return count

func main() -> void:
	service=world.content523
	world.level=90
	world.gold=100000
	world._update_hud()
	fixture(0,0,[])
	if not check(Content.models().elf.get("ok",false),"the original 요정 숲 model") or not await open_page():return
	var shown: Array=[]
	texts(page(),shown)
	evidence["own_page"]=shown
	check(shown.has("요정 숲 방어전 · 듀펠게넌 잔당 토벌 · Lv 80") and shown.has("누적 승리 0회 · 이번 주 0회(보상은 매주 수요일 05시 초기화) · 승리: 해당 지역의 몬스터를 모두 처치"),"the heading and the rules stay: "+str(shown))
	check(shown.has("요정 숲 방어전 입장·보상") and page().find_child("ElfForest523Cards",true,false)==null and page().find_child("ElfForest523Rewards",true,false)==null,"one entry button for the cards and rewards")
	check(shown.has("영지 퀘스트") and page().find_children("TerritoryQuest523Go_*","Button",true,false).size()==2,"영지 퀘스트 stays on the page")
	var before: Dictionary=usage()
	if not await open_original():return
	await frames(20)
	var opened: Dictionary=usage()
	evidence["memory"]={"before":before,"open":opened,"page_nodes":subtree(window()._scene)}
	await parts()
	await refusals()
	await claims()
	await layer()
	await back_order()
	await field_buttons()
	await freed()
	await run_line()
	await entry()
	completed=true

func parts() -> void:
	await shot("page")
	for name: String in WINDOW.HIDDEN+["ListView_Button","Mission_Dungeon_Special"]:
		check(not window()._out.keys().any(func(key: String) -> bool:return key.ends_with("/"+name)),name+" is not mounted")
	check(window()._out.keys().filter(func(key: String) -> bool:return key.contains("Mission_Dungeon_ElfDefense/") and str(window()._out[key].kind)=="Button").size()==2,"the page's only buttons are Btn_Back and Btn_Reward")
	check(label(WINDOW.NOTICE)=="듀펠게넌 잔당 토벌 · Lv 80 · 승리: 해당 지역의 몬스터를 모두 처치\n누적 승리 0회 · 이번 주 0회(보상은 매주 수요일 05시 초기화)","the rules in Label_Notice: "+label(WINDOW.NOTICE))
	check(cards().size()==6 and quest_cell()!=null and str(quest_cell().name)=="ElfForest523Reward_1" and quest_cell().get_meta("state")=="progress","six cards and the first reward, 진행 중")
	var located: Dictionary=window()._locate(window()._scene,window()._out,"Mission_Dungeon_ElfDefense")
	var clip: Node2D=located.player.source_nodes[located.offset].get_meta("source_project_player")
	var at: float=clip._frame
	await frames(4)
	check(clip.is_processing() and clip._frame!=at and not clip._hidden_clock,"the page's loop clip runs while shown")
	window()._scene.hide()
	await frames(3)
	check(clip._hidden_clock,"a hidden page samples no frame of its clip")
	window()._scene.show()
	await frames(3)
	check(not clip._hidden_clock,"shown again it goes on")
	if headless():return
	var view: Rect2=root.get_visible_rect()
	var spots: Array=[["Btn_Back",area("Btn_Back")],["Btn_Reward",area("Btn_Reward")]]
	for cell: Node in cards():spots.append([str(cell.name),cell.get_child(0).get_meta("entrance")])
	var seen: Array=[]
	for i: int in spots.size():
		var own: Rect2=rect(spots[i][1])
		seen.append([spots[i][0],str(Rect2i(own))])
		check(view.encloses(own),"%s is wholly on screen: %s in %s" % [spots[i][0],str(own),str(view)])
		for j: int in range(i+1,spots.size()):check(not own.grow(-0.5).intersects(rect(spots[j][1])),"%s and %s do not overlap" % [spots[i][0],spots[j][0]])
	evidence["spots"]=seen
	check(view.encloses(rect(quest_cell())),"the quest row is on screen")
	for node: Node in root.find_children("*","Button",true,false):
		if str((node as Button).text) in ["보스 기술","기란 마을로"]:
			evidence[str((node as Button).text)]=(node as Button).is_visible_in_tree()
			if str((node as Button).text)=="보스 기술":check(not (node as Button).is_visible_in_tree(),"보스 기술 is hidden under the page")

func refusals() -> void:
	var held: String=holdings()
	# A grade that needs wins, the level, the adena.
	await tap_at(center(cards()[3].get_child(0).get_meta("entrance")))
	check(is_page_open() and holdings()==held and str(page().last_result.get("reason","")).contains("승리가 더 필요"),"a locked grade: "+str(page().last_result))
	check(label(WINDOW.NOTICE).ends_with("\n승리가 더 필요한 단계입니다 (현재 0승)"),"its reason is shown on the page: "+label(WINDOW.NOTICE))
	await shot("refusal")
	world.level=79
	window().refresh()
	await frames(4)
	await tap_at(center(cards()[0].get_child(0).get_meta("entrance")))
	check(is_page_open() and holdings()==held and str(page().last_result.get("reason",""))=="80레벨부터 이동할 수 있습니다","a low level: "+str(page().last_result))
	world.level=90
	world.gold=9999
	window().refresh()
	await frames(4)
	var poor: String=holdings()
	await tap_at(center(cards()[0].get_child(0).get_meta("entrance")))
	check(is_page_open() and holdings()==poor and str(page().last_result.get("reason",""))=="아데나 부족 (10000 필요)","too little adena: "+str(page().last_result))
	world.gold=100000

## One claim by tap on `button`, against the same claim called directly.
func same_claim(win_no: int, button: Control, what: String) -> void:
	var keep: Dictionary={"state":service.state.duplicate(true),"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true),"gold":world.gold}
	var direct: Dictionary=service.claim_elf_reward(win_no)
	var wanted: String=holdings()
	service.state=keep.state;world.inventory=keep.inventory;world.item_instances=keep.item_instances;world.gold=keep.gold
	await tap_at(center(button))
	check(direct.get("ok",false) and page().last_result.get("granted",[])==direct.get("granted",[]) and holdings()==wanted,"%s: win %d gives what the old claim gives: %s" % [what,win_no,str(page().last_result)])

func claims() -> void:
	fixture(3,3,[])
	await frames(6)
	check(cards()[3].get_child(0).source_nodes.has(3292)==false and cards()[4].get_child(0).source_nodes.has(3292),"three wins open four grades")
	for win_no: int in [1,2,3]:
		check(str(quest_cell().name)=="ElfForest523Reward_%d" % win_no and quest_cell().get_meta("state")=="claim","the row offers win %d" % win_no)
		if win_no==1:await shot("claim")
		await same_claim(win_no,quest_cell().get_meta("claim"),"quest row")
	check(str(quest_cell().name)=="ElfForest523Reward_4" and quest_cell().get_meta("state")=="progress","then the next reward, 진행 중")
	fixture(12,12,[1,2,3,4,5,6,7,8,9,10,11])
	await frames(6)
	check(str(quest_cell().name)=="ElfForest523Reward_12","only the refused reward is left")
	var held: String=holdings()
	await tap_at(center(quest_cell().get_meta("claim")))
	check(holdings()==held and str(page().last_result.get("reason","")).contains("보상 보존"),"it is refused as before: "+str(page().last_result))
	check(page().find_child("ElfForest523Open",true,false).text=="요정 숲 방어전 입장·보상","a reward that is always refused is no hint")
	fixture(3,3,[])
	check(page().find_child("ElfForest523Open",true,false).text=="요정 숲 방어전 입장·보상 · 받을 보상 있음","a reward to claim is hinted on 요정 숲·영지 활동")

func layer() -> void:
	var button: Control=area("Btn_Reward")
	var place: Vector2=center(button)
	await tap_at(place)
	if not check(window().rewards_open and reward_rows().size()==12 and cards().is_empty() and quest_cell()==null,"Btn_Reward shows the twelve rows in place of the cards"):return
	check(not button.is_visible_in_tree(),"Btn_Reward is hidden meanwhile")
	var states: Array=reward_rows().map(func(cell: Node) -> String:return str(cell.get_meta("state")))
	check(states==["claim","claim","claim","progress","progress","progress","progress","progress","progress","progress","progress","progress"],"the rows' own states: "+str(states))
	await shot("rewards")
	var held: String=holdings()
	await tap_at(place)
	check(window().rewards_open and reward_rows().size()==12 and holdings()==held,"a tap where Btn_Reward was does nothing")
	if not headless():
		var view: Rect2=root.get_visible_rect()
		var last: Array=[]
		for cell: Node in reward_rows():
			var own: Rect2=rect(cell)
			check(view.encloses(own) and not last.any(func(other: Rect2) -> bool:return other.grow(-0.5).intersects(own)),"%s is on screen, apart from the others" % cell.name)
			last.append(own)
	await same_claim(2,reward_rows()[1].get_meta("claim"),"reward layer")
	check(window().rewards_open and reward_rows()[1].get_meta("state")=="complete" and reward_rows()[0].get_meta("state")=="claim","the claimed row shows 완료, the layer stays")

func back_order() -> void:
	await tap_at(center(reward_rows()[2].get_meta("slots")[0]))
	await frames(6)
	check(controller.item_tooltip_is_open(),"a reward slot opens the item popup")
	await shot("item_popup")
	BACK.press_escape(root);await frames(8)
	check(not controller.item_tooltip_is_open() and window().rewards_open,"back 1: the item popup")
	BACK.press_escape(root);await frames(8)
	check(is_page_open() and not window().rewards_open and cards().size()==6,"back 2: the rewards")
	BACK.press_escape(root);await frames(8)
	check(not is_page_open() and hud.workspace.visible and page()!=null and page().is_visible_in_tree() and hud.active_section=="field_activities523","back 3: the page, 요정 숲·영지 활동 is back")
	await shot("own_page")
	# The same by Btn_Back, from the rewards.
	if await open_original():
		check(not window().rewards_open and cards().size()==6,"it opens on the cards again")
		await tap_at(center(area("Btn_Reward")))
		await tap_at(center(area("Btn_Back")))
		check(is_page_open() and not window().rewards_open,"Btn_Back: the rewards")
		await tap_at(center(area("Btn_Back")))
		check(not is_page_open() and hud.workspace.visible,"Btn_Back: the page")

## The field's own buttons under the page take no tap, and the page stays.
func field_buttons() -> void:
	if headless() or not await open_original():return
	var spots: Array=[]
	for node: Node in root.find_children("*","Button",true,false):
		if str(node.name).begins_with("QuickPage_") or str((node as Button).text) in ["기란 마을로","보스 기술"]:spots.append([str(node.name),center(node)])
	var slots: Variant=controller.get("_quickslot_view").get("_scene") if controller.get("_quickslot_view")!=null else null
	if slots is Node2D:
		for button: Node in slots.find_children("*","Node2D",true,false):
			var input: Variant=button.get("_input_area")
			if input is Control and spots.size()<14:spots.append([str(button.get_parent().name),center(input)])
	evidence["field_buttons"]=spots.size()
	check(spots.size()>=3,"the field's buttons were found: "+str(spots))
	for spot: Array in spots:
		if not root.get_visible_rect().has_point(spot[1]):continue
		var held: String=holdings()
		var stood: Vector2=world.player.global_position
		var pages: Array=world._quickslot_pages().duplicate(true)
		await tap_at(spot[1])
		check(holdings()==held and world.player.global_position==stood and is_page_open(),"%s under the page takes no tap" % spot[0])
		check(world._quickslot_pages()==pages,"%s: the quick-slot page stays" % spot[0])
	if is_page_open():window()._close_requested()
	await frames(6)

func freed() -> void:
	await frames(20)
	var first: Dictionary=usage()
	var screen: Array[int]=[screen_nodes()]
	if not await open_original():return
	await frames(20)
	var scene: WeakRef=weakref(window()._scene)
	evidence.memory["open_again"]=usage()
	screen.append(screen_nodes())
	window()._close_requested()
	await frames(20)
	var second: Dictionary=usage()
	screen.append(screen_nodes())
	evidence.memory["screen_nodes"]=screen
	evidence.memory["closed"]=first
	evidence.memory["closed_again"]=second
	check(screen[1]-screen[0]>=500,"the count sees the open page: %s" % str(screen))
	check(window()._scene==null and window()._content==null and scene.get_ref()==null and screen[2]-screen[0]<=10,"closing frees the page: %s" % str(evidence.memory))
	BACK.press_escape(root);await frames(10)
	check(hud.workspace.visible and hud.active_section=="menu","back 4: the menu")
	BACK.press_escape(root);await frames(10)
	check(not hud.workspace.visible,"back 5: the field")

func run_line() -> void:
	var next: Dictionary=service.state.duplicate(true)
	next.elf.run={"grade":2,"land":51122,"target":18,"kills":5}
	if not await open_page():return
	# The world ends a run on another Land at its next tick: read at once.
	service.state=next
	page().refresh()
	var shown: Array=[]
	texts(page(),shown)
	check(shown.any(func(text: String) -> bool:return text.contains(" · 진행 5/18 · 승리: ")),"a run's progress on the page: "+str(shown))
	if await open_original():
		service.state=next
		window().refresh()
		check(label(WINDOW.NOTICE).ends_with(" · 진행 5/18"),"and on the original page")

func entry() -> void:
	fixture(3,3,[2])
	world.gold=100000
	await frames(6)
	# No tick between the entry and the comparison (it counts the monsters).
	world.set_process(false)
	var start: Dictionary=service.state.duplicate(true)
	var target: Control=cards()[1].get_child(0).get_meta("entrance")
	await tap_at(center(target))
	await frames(20)
	var by_tap: String=section()
	check(int(service.here().get("land_id",0))==51132 and int(world.gold)==90000,"grade 1 entered for 10,000 adena")
	check(not is_page_open() and not hud.workspace.visible,"an entry closes the windows")
	await shot("entered")
	service.state=start
	world.gold=100000
	var direct: Dictionary=service.enter_elf(12)
	check(direct.get("ok",false) and section()==by_tap and int(world.gold)==90000,"the saved content523 state equals the direct entry's")
	world.set_process(true)

func finish(ran: bool) -> void:
	print("ELF_DEFENSE_PAGE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"completed":completed,"evidence":evidence},ran,"the original 요정 숲 방어전 page on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-dir="):shots=arg.trim_prefix("--shot-dir=")
	if not shots.is_empty():DirAccess.make_dir_recursive_absolute(shots)
	pack_free()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	controller=hud.original_main_ui_controller
	await frames(30)
	if not is_instance_valid(controller) or controller.get("_pack")==null or controller.get("_menu_scene")==null:
		# Without the UI pack the page keeps its own section.
		hud.open_content523()
		await frames(6)
		check(page()!=null and page().find_child("ElfForest523Open",true,false)==null,"no entry button without the UI pack")
		await finish(false)
		return
	await main()
	check(completed,"every part ran")
	await finish(true)
