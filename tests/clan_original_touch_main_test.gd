extends SceneTree
## Only run in a new XDG_DATA_HOME with the installed UI52 and 523 index.
## No profile, inventory, or resource bytes are distributed with the test.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const Roster=preload("res://scripts/ui/original_ui/source_clan_roster.gd")
var world: Node
var hud: Node
var controller: Node
var failures: Array[String]=[]
var checks:=0
var roster_done:=false
var reviews_done:=false
var management_done:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CLAN_ORIGINAL_TOUCH_FAIL ",label)
	return ok

func frames(count: int=4) -> void:
	for i: int in count:await process_frame

func run() -> void:
	check(Roster.read_records("user://missing-clan-index.json").is_empty(),"missing index")
	var test_file:=FileAccess.open("user://truncated-clan-index.json",FileAccess.WRITE)
	test_file.store_string("{}")
	test_file.close()
	check(Roster.read_records("user://truncated-clan-index.json").is_empty(),"truncated index")
	var mounted:=Array(OS.get_cmdline_user_args()).any(func(arg: String)->bool:return arg.begins_with("--source523-pack="))
	if mounted and check(not FileAccess.file_exists("user://twilight_v20_save.json"),"empty sandbox"):
		root.size=Vector2i(2408,1080)
		world=load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene=world
		world.set_process(false)
		world.save_timer=-100000
		hud=world.hud
		if check(QA.enter_game(world),"Main class selection"):
			await frames()
			world.field_population.set_process(false)
			world.player.set_physics_process(false)
			world.player.auto_enabled=false
			world._clear_monsters()
			await QA.wait_for_aden_source(self,world)
			await frames(8)
			controller=hud.original_main_ui_controller
			if check(is_instance_valid(controller),"installed original UI"):
				await roster()
				await reviews()
				await management()
		world.queue_free()
		await frames()
	if mounted:check(roster_done and reviews_done and management_done,"completed touch sequence")
	print("CLAN_ORIGINAL_TOUCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"installed":mounted},mounted,"original clan windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func tap(control: Control,label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),label+" visible"):return false
	var point:=control.get_global_transform_with_canvas()*(control.size*0.5)
	if not check(root.get_visible_rect().has_point(point),label+" on screen"):return false
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.pressed=down
		event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(6)
	return true

func find_button(node: Node,method: String,argument: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var btn: Variant=node.get_meta("source_button")
		if is_instance_valid(btn) and "_activation" in btn and btn._activation.is_valid() and btn._input_available():
			if str(btn._activation.get_method())==method and (argument.is_empty() or argument in str(btn._activation.get_bound_arguments())):return btn._input_area
	for child: Node in node.get_children():
		var item:=find_button(child,method,argument)
		if item!=null:return item
	return null

func press(method: String,argument: String="") -> bool:
	return await tap(find_button(hud,method,argument),method+" "+argument)

## The node of an original scene is on screen with visible pixels.
func _drawn(node_name: String,member: String) -> bool:
	return hud.find_children(node_name,"Node2D",true,false).any(func(node: Node) -> bool: return node.get_meta("original_ui_source",{}).get("scene")==member and node.is_visible_in_tree() and (node.get_meta("source_display_color",Color.TRANSPARENT) as Color).a>0.9)

func menu(id: String) -> bool:
	hud._close_workspace()
	await frames()
	if not await tap(Shell.area(controller._menu_scene,Menu.ALL),"menu"):return false
	return await local(hud.workspace.find_child("MenuTile_"+id,true,false),id)

func local(control: Control,label: String) -> bool:
	if not check(is_instance_valid(control),label):return false
	var parent:=control.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(control)
		parent=parent.get_parent()
	await frames(4)
	return await tap(control,label)

func roster() -> void:
	preload("res://scripts/boot/build_flags.gd").release_screens_preview=true
	world.gold=200000000
	world.level=90
	world.exp_need=world.EXP_PROGRESSION.table_requirement(90)
	if not await menu("clan523"):return
	var window: RefCounted=controller.clan_window()
	if not check(window!=null and window.is_open(),"original clan frame"):return
	window.set_name_text("")
	if not await press("_create_requested"):return
	check(not hud.has_node("Root/TwilightConfirmation") and not world.clan523.has_clan(),"an empty name is refused before the question")
	window.set_name_text("검증")
	var funds: int=world.gold
	if not await press("_create_requested"):return
	if not await cancel_review():return
	check(not world.clan523.has_clan() and world.gold==funds,"취소 founds nothing and pays nothing")
	if not await press("_create_requested"):return
	if not await press("_accept"):return
	check(world.clan523.has_clan() and world.gold==funds-100000,"확인 founds the clan for its fee once")
	var service: Object=world.ai_users
	service.state.reset()
	if not await relation(window,service):return
	if not await donation(window):return
	for i: int in 10:
		var id: String="test"+str(i)
		service.state.state.roster[id]={"id":id,"name":"유저"+str(i),"class_id":"knight","level":45,"exp":0,"alignment":100,"clan":"","personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30}
		check(service.society().add_request(id),"eligible "+id)
		service.state.state.requests[id]=service.society().now()-60*(10-i)
	window.refresh()
	await frames()
	if not await press("_manage","requests"):return
	if not check(window.is_open() and window.roster.section=="requests","native requests"):return
	if not await press("_press","reject"):return
	check(service.state.state.requests.size()==9 and not service.state.state.requests.has("test0"),"reject one")
	if not await press("_press","accept"):return
	check(service.state.state.requests.size()==8 and service.society().member_count()==2,"accept one")
	if not await press("_manage","members"):return
	if not check(window.is_open() and window.roster.section=="members","native members"):return
	if not await press("_press","test1"):return
	if not await press("_press","appoint"):return
	check(_drawn("Text_Title","UI/Clan/Clan_Popup_Join_Appoint.csb"),"the appointment popup is drawn, not only touchable")
	if not await press("_press","cancel"):return
	check(window.roster.appoint==0 and service.state.member("test1").get("rank",-1)==3,"appointment cancel")
	if not await press("_press","appoint"):return
	if not await press("_press","pick"):return
	if not await press("_press","rank"):return
	check(service.state.member("test1").get("rank",-1)==2,"guard assignment")
	if not await press("_press","test1"):return
	if not await press("_press","expel"):return
	if not await cancel_review():return
	check(service.society().member_count()==2,"cancel expulsion")
	if not await press("_manage","info"):return
	check(window.roster.section.is_empty() and window.is_open(),"back to information")
	hud._close_workspace()
	await frames()
	if not check(world._save_game(true)==OK,"save"):return
	world._load_game(true)
	await frames(6)
	check(service.state.member("test1").get("rank")==2 and service.state.state.requests.size()==8,"persist members and requests")
	if not await menu("clan523"):return
	if not await press("_manage","members"):return
	check(window.is_open() and window.roster.section=="members","reopen roster")
	if not await press("_press","test1"):return
	if not await press("_press","expel"):return
	if not await press("_accept"):return
	check(service.society().member_count()==1,"confirm expulsion once")
	service.state.state.requests.clear()
	if not await press("_manage","requests"):return
	check(window.roster.section=="requests" and find_button(hud,"_press","accept")==null,"empty request list")
	for section: String in ["members","requests"]:
		if not await menu("clan_manage523"):return
		if not await local(hud.workspace.find_child("ClanSection_"+section,true,false),section):return
		check(window.is_open() and window.roster.section==section and not hud.workspace.visible,"management shortcut "+section)
	roster_done=true

func shown_text(suffix: String) -> String:
	for node: Node in hud.find_children(suffix.get_file(),"Node2D",true,false):
		if node.is_visible_in_tree() and node.has_meta("source_text") and node.get_meta("original_ui_source",{}).get("scene")==suffix.get_base_dir():return "".join(node.get_meta("source_text").source_lines)
	return ""

## 혈맹 정보's 적대 / 동맹 side: listed, a day before 삭제, then deleted.
func relation(window: RefCounted,service: Object) -> bool:
	if not check(window.relation.available(window._pack),"original relation pages"):return false
	var enemy: String="UI/Clan/Clan_Tab_Join_Info_Enemy.csb"
	check(shown_text(enemy+"/Text_Number")=="적대 혈맹 0/120" and shown_text(enemy+"/Text_Message")=="적대 혈맹이 없습니다.","an empty enemy list names its limit")
	check(shown_text("UI/Clan/Clan_Tab_Join_Info.csb/Text_Member_1")=="1/50","혈맹 인원 shows its limit")
	check(service.clan_action("enemy","wind").get("ok",false),"fixture: a declared clan")
	window.refresh()
	await frames()
	check(shown_text(enemy+"/Text_Number")=="적대 혈맹 1/120" and shown_text("UI/Clan/Clan_List_Join_Enemy.csb/Label_Name")=="바람길","the declared clan is listed")
	if not await press("_toggle","wind"):return false
	if not await press("_delete"):return false
	check(service.state.declared("wind") and not hud.has_node("Root/TwilightConfirmation"),"삭제 waits a day after the declaration")
	service.state.state.declared["wind"]=int(service.state.now())-90000
	window.refresh()
	await frames()
	if not await press("_delete"):return false
	if not await cancel_review():return false
	check(service.state.declared("wind"),"취소 keeps the enemy")
	if not await press("_delete"):return false
	if not await press("_accept"):return false
	check(not service.state.declared("wind") and shown_text(enemy+"/Text_Number")=="적대 혈맹 0/120","확인 deletes it")
	for tab: String in ["ally","request"]:
		if not await press("_select",tab):return false
		check(window.relation.tab==tab,"relation tab "+tab)
	check(shown_text("UI/Clan/Clan_Tab_Join_Info_Request.csb/Text_Message")=="동맹 요청이 없습니다.","no request waits")
	return true

func donation(window: RefCounted) -> bool:
	var before: Array=[world.gold,world.clan523.export_state()]
	if not await press("_open_donate"):return false
	if not await press("_donate_requested"):return false
	if not await cancel_review():return false
	check(world.gold==before[0] and world.clan523.export_state()==before[1],"취소 donates nothing")
	if not await press("_donate_requested"):return false
	if not await press("_accept"):return false
	check(world.gold==before[0]-200000 and str(hud.message_label.text).begins_with("200,000 아데나를 기부하고 혈맹 경험치 90EXP"),"확인 donates once and names what was given")
	if not await press("_item_info"):return false
	check(controller.item_tooltip_is_open() and window.donate_is_open(),"a weekly reward opens its item information")
	hud._close_workspace()
	await frames()
	return await menu("clan523")

func find_text(node: Node,text: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node is Button and text in node.text:return node
	for child: Node in node.get_children():
		var found:=find_text(child,text)
		if found!=null:return found
	return null

func cancel_review() -> bool:
	var review:=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(review!=null and review.get_script().resource_path.ends_with("/source_main_awakening_review.gd"),"original message box"):return false
	if not await tap(review.cancel_button,"cancel"):return false
	return check(not hud.has_node("Root/TwilightConfirmation"),"dismissed")

func reviews() -> void:
	if not await menu("restart"):return
	if not await cancel_review():return
	check(world.player.is_inside_tree() and current_scene==world,"cancel restart keeps the active character")
	if not await menu("settings"):return
	if not await press("_tab_requested","info"):return
	if not await press("_details_requested"):return
	if not await local(find_text(hud,"저장본 불러오기"),"load review"):return
	if not await cancel_review():return
	var rt: RefCounted=world.expedition_local
	rt.state.storage["166594:1:0"]=1
	var before: Dictionary=rt.state.storage.duplicate(true)
	var gold: int=world.gold
	var diamonds: int=rt.diamond_balance()
	# 인형 탐험 opens from 마법인형 > 탐험 (no menu tile beside it).
	if not await menu("마법인형"):return
	if not await press("_explore_requested"):return
	var dispatch=controller.feature_window("doll_explore")
	if not await press("_storage"):return
	if not check(dispatch.popup=="storage","original storage opens on installed packs"):return
	if not await press("_close_popup"):return
	check(dispatch.popup=="" and rt.state.storage==before,"cancel original storage without withdrawing")
	# Exercise the older storage and exchange actions on a selection that
	# lacks the optional index, without changing any installed pack files.
	var selected:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","user://missing-storage-selection/icons.json")
	dispatch._complete.clear() # the open window keeps the records it has read
	var fallback:=await press("_storage")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",selected)
	if not fallback:return
	for button: String in ["ExpeditionExchangeDiamonds","ExpeditionOpenBox"]:
		if not await local(hud.find_child(button,true,false),button):return
		if not await cancel_review():return
		check(rt.state.storage==before and gold==world.gold and diamonds==rt.diamond_balance(),"cancel preserves reward and balances")
	reviews_done=true

## 혈맹 관리: 적대 선포 and 추방 ask first, a raid starts from the original
## popup, and the 아지트 NPCs refuse with the original lines.
func management() -> void:
	var service: Object=world.ai_users
	service.state.state.roster["foe"]={"id":"foe","name":"적","class_id":"knight","level":45,"exp":0,"alignment":100,"clan":"crimson","personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30}
	hud.open_clan_manage523("diplomacy")
	await frames()
	check(hud.workspace.find_children("*","Label",true,false).any(func(label: Label) -> bool:return label.text.begins_with("붉은달") and label.text.contains("전쟁 중")),"a clan that fights us is named at war, as on the AI 유저 screen")
	if not await local(hud.workspace.find_child("ClanEnemy_wind",true,false),"declare"):return
	if not await cancel_review():return
	check(not service.state.declared("wind"),"취소 declares nothing")
	if not await local(hud.workspace.find_child("ClanEnemy_wind",true,false),"declare again"):return
	if not await press("_accept"):return
	check(service.state.declared("wind"),"확인 declares once")
	hud.open_clan_manage523("raids")
	await frames()
	var raids: Array=hud.workspace.find_children("*","Label",true,false).map(func(label: Label) -> String:return label.text)
	check(not raids.any(func(line: String) -> bool:return line.contains("할파스") or line.contains("ServerLimitset") or line.contains(" HP ")),"no closed server raid and no raw HP in the list")
	if not await local(hud.workspace.find_child("ClanRaidList",true,false),"raid list"):return
	var popup: RefCounted=controller.feature_window("clan_raid")
	if not check(popup!=null and popup.is_open() and not hud.workspace.visible,"the original 혈맹 레이드 popup opens"):return
	check(int(popup.last_result.filled.raids)==7 and int(popup.last_result.filled.pictures)==7,"seven raids with their original pictures: "+str(popup.last_result.filled))
	if not await press("_locked"):return
	check(popup.selected==0 and str(hud.message_label.text).begins_with("혈맹레벨 10"),"a raid above the clan level says its level")
	world.clan523.state.experience=20000000
	popup.refresh()
	await frames()
	if not await press("_select"):return
	if not await press("_portal"):return
	check(popup.selected==1 and world.clan523.state.get("raid",{}).get("active",{}).is_empty() and hud.message_label.text=="차원의 열쇠가 부족합니다.","포탈생성 without the key starts nothing")
	world.clan_raid_account.weeks={"1":popup.RAID.week_key(service.raid.now())}
	popup.refresh()
	await frames()
	if not await press("_cleared"):return
	check(str(hud.message_label.text).begins_with("이미 클리어한 레이드입니다") and str(hud.message_label.text).contains("(월) 05:10"),"a raid cleared this week says when it opens: "+str(hud.message_label.text))
	if not await press("_portal"):return
	check(world.clan523.state.get("raid",{}).get("active",{}).is_empty() and str(hud.message_label.text).begins_with("이미 클리어한 레이드입니다"),"포탈생성 of a cleared raid gives that reason, not the missing key")
	world.clan_raid_account.weeks={"1":popup.RAID.week_key(service.raid.now())-7}
	if not await press("_cleared"):return
	check(popup.selected==1 and popup.is_open() and not service.raid.cleared_this_week(1),"a window left open over the reset selects the raid again")
	world.clan_raid_account.weeks={}
	hud._close_workspace()
	var town=preload("res://scripts/npc/source523_town_npcs.gd")
	check(town.hideout_refusal(world,{"source523_category":"AgitTeleporter"})=="아지트가 없습니다." and town.hideout_refusal(world,{"source523_category":"AgitMerchant"})=="지금은 이용할 수 없습니다.","아지트 NPCs refuse with the original lines")
	world.clan523.state.experience=0
	check(town.hideout_refusal(world,{"source523_category":"AgitMerchant"}).contains("혈맹 레벨 4") and town.hideout_refusal(world,{"source523_category":"Merchant"}).is_empty(),"the rent names its clan level; other NPCs are untouched")
	management_done=true
