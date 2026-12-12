extends SceneTree
## The offline 우편함 (unconfirmed523 mailbox domain) and the original 523 우편
## window (source_main_post_window.gd, PostScene / Post_Tab_Post).
## Pack-free: the mailbox keeps only owner-deposited mails of resolved
## rewards (no duplicate receipt, no UI deposit), a claim returns exactly the
## mail's rewards and removes it, 모두 받기 empties it, an older save without
## the mailbox still validates, and the HUD routes the 우편함 menu cell
## (MainMenuUIButtons 216, row 4 column 3) to the window.
## With --source523-pack (actual Main): an empty mailbox opens PostScene with
## "받은 편지가 없습니다."; two deposited mails list newest first with their
## original item pictures; 받 기 puts that mail's item in the bag through
## runtime.execute (saved) and 모두 받기 receives the rest.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const MAILBOX=preload("res://scripts/unconfirmed523/mailbox_domain.gd")
const RUNTIME=preload("res://scripts/unconfirmed523/runtime.gd")
## 체력 회복제 (ItemClass 233) and 아인하사드의 축복.
const ITEM: int=233
const PostWindow=preload("res://scripts/ui/original_ui/source_main_post_window.gd")
class Table:
	extends RefCounted
	var rows: Dictionary={"Currency":{174:{"Name":"Einasad","IconID":1859},1:{"IconID":7}},"Reward":{9:{"RewardTypeID":1,"RewardIconID":8}},"Icon":{1859:{"AssetID":3773},7:{"AssetID":21},8:{"AssetID":22}}}
	func row(table: String, key: int) -> Dictionary:return rows.get(table,{}).get(key,{})

# Isolate just publication, source readiness and presentation. Exercise the
# actual mailbox proposal, revision check, reward staging and validation.
class MailRuntime:
	extends "res://scripts/unconfirmed523/runtime.gd"
	var commits: int=0
	var saved: String=""
	func context() -> Dictionary:return {}
	func _publish(staged: Dictionary, _rewards: Array=[], _assumptions: Array=[]) -> Dictionary:
		saved=JSON.stringify(staged.unconfirmed523)
		commits+=1
		world.gold=staged.gold
		state=staged.unconfirmed523
		busy=false
		return {"ok":true}

class MailView:
	extends "res://scripts/ui/original_ui/source_main_post_window.gd"
	var fixture: RefCounted
	func _runtime() -> Object:return fixture
	func _stage() -> Dictionary:return {"ok":true}
	func claim_button() -> Callable:return _spec()[T+"Nd_List/Btn_Confirm"].activate
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("POST_WINDOW_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _pack_free() -> void:
	var table:=Table.new()
	check(PostWindow.reward_asset(table,{"kind":"blessing"})==3773,"Einasad icon through Currency and Icon")
	check(PostWindow.reward_asset(table,{"kind":"currency","id":1})==21,"currency reward icon")
	check(PostWindow.reward_asset(table,{"kind":"experience","source_reward_id":9})==22,"original experience reward icon")
	check(PostWindow.reward_asset(table,{"kind":"experience","source_attributes":{"RewardIconID":8}})==0,"stored icon data never supplies a picture")
	table.rows.Currency[174].Name="Different"
	check(PostWindow.reward_asset(table,{"kind":"blessing","source_reward_id":9})==0,"no mismatched currency or reward type icon")
	var box=MAILBOX.new()
	var state: Dictionary=box.initial_state()
	check(box.validate_state(state).is_empty(),"an empty mailbox validates")
	var first: Dictionary=box.deposit(state,"패스","보상 1",[{"kind":"item","id":ITEM,"amount":3}],"pass:1:1:false",100)
	check(first.get("ok",false) and int(first.mail_id)==1,"an owner deposits a mail of resolved rewards")
	state=first.state
	check(not box.deposit(state,"패스","보상 1",[{"kind":"item","id":ITEM,"amount":3}],"pass:1:1:false",101).get("ok",true),"the same receipt is not mailed twice")
	check(not box.deposit(state,"x","y",[{"kind":"pass_exp","id":1,"amount":3}],"other",101).get("ok",true) and not box.deposit(state,"x","y",[],"empty",101).get("ok",true),
		"only bag rewards (item, currency, blessing, experience) are mailed")
	var second: Dictionary=box.deposit(state,"패스","보상 2",[{"kind":"blessing","id":0,"amount":200}],"pass:1:2:false",102)
	state=second.state
	check(box.mails(state).map(func(mail: Dictionary) -> int: return int(mail.id))==[2,1],"mails list newest first")
	var claimed: Dictionary=box.propose({"action":"mail_claim","mail_id":1},{},state)
	check(claimed.get("ok",false) and claimed.rewards==[{"kind":"item","id":ITEM,"amount":3}] and box.mails(claimed.state).size()==1,"a claim returns that mail's rewards and removes it")
	check(not box.propose({"action":"mail_claim","mail_id":1},{},claimed.state).get("ok",true),"a received mail cannot be claimed again")
	var all: Dictionary=box.propose({"action":"mail_claim_all"},{},state)
	check(all.get("ok",false) and all.rewards.size()==2 and box.mails(all.state).is_empty(),"모두 받기 returns every mail's rewards")
	check(not box.propose({"action":"mail_claim_all"},{},all.state).get("ok",true),"모두 받기 on an empty mailbox is refused")
	check(not box.propose({"action":"deposit","from":"x"},{},state).get("ok",true),"the UI request path cannot deposit")
	var tampered: Dictionary=state.duplicate(true)
	tampered.mails[0].id=2
	check(not box.validate_state(tampered).is_empty(),"duplicate mail numbers are refused")
	check(RUNTIME.OPTIONAL_DOMAINS==["mailbox"] and RUNTIME.DOMAIN_PATHS.get("mailbox")=="mailbox_domain","the mailbox is an optional unconfirmed523 domain")
	var post_text: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_post_window.gd")
	check(post_text.contains("{\"role\":\"source_text\",\"text\":\"미해석\"} if BUILD_FLAGS.developer_ui() else {\"exclude\":true}"),"the validity line shows 미해석 only on developer builds")
	var runtime=RUNTIME.new()
	runtime.domains={"events":RefCounted.new(),"mailbox":box}
	var old_save: Dictionary={"schema":1,"revision":3,"domains":{"events":{}},"event_counters":{},"bonus_rewards":[],"event_receipts":{}}
	check(runtime.validate(old_save).is_empty(),"a save from before the mailbox still validates")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("\"refine523\",\"post\",\"guardians\"") and hud_text.contains("\"post\": open_post()") and hud_text.contains("_open_original_feature(\"post\")"),
		"the 우편함 menu cell (MainMenuUIButtons 216: row 4, column 3) opens the original window")
	check(FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_menu_tiles.gd").contains("\"post\":\"UI/CsbFile/MainMenu/MainMenu_Post.csb\""),"the menu cell uses the original MainMenu_Post tile")

func _stock(world: Node) -> int:
	var total: int=0
	for name: String in world.inventory:
		var record: Dictionary=world._find_catalog_item_record(name)
		if RUNTIME.native_id(record)==ITEM:total+=int(world.inventory[name])
	return total

func _fixture_touch(view: MailView, callback: Callable) -> Dictionary:
	var button:=preload("res://scripts/ui/original_ui/source_button.gd").new()
	view._scene.add_child(button)
	button.bind_activation(callback,Vector2(64,32),true)
	var touch:=InputEventScreenTouch.new()
	touch.index=4
	touch.position=button._input_area.get_global_transform_with_canvas()*Vector2(32,16)
	touch.pressed=true
	check(button.handle_native_touch(touch,touch.position).handled,"mail button press")
	touch.pressed=false
	var result: Dictionary=button.handle_native_touch(touch,touch.position)
	check(result.activated,"mail button release")
	button.free()
	return result.get("result",{})

func _main_fixture() -> void:
	var host: Node=load("res://Main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	check(QA.enter_game(host,"기사"),"isolated Main entry")
	host.save_timer=-100000
	await process_frame
	var before: int=host.gold
	var runtime:=MailRuntime.new()
	runtime.world=host
	runtime.source._loaded=true
	runtime._source_configured=true
	var box:=MAILBOX.new()
	runtime.domains={"mailbox":box}
	var currency: Array=[{"kind":"currency","id":1,"amount":17}]
	runtime.state.domains["mailbox"]=box.deposit(box.initial_state(),"fixture","a",currency,"a",1).state
	var view:=MailView.new()
	view.fixture=runtime
	view._hud=weakref(host.hud)
	view._scene=Node2D.new()
	host.add_child(view._scene)
	check(view._read().ok and view._mails.size()==1,"one displayed mail")
	var stale: Callable=view.claim_button()
	runtime.state.domains["mailbox"]=box.deposit(runtime.state.domains["mailbox"],"fixture","b",currency,"b",2).state
	runtime.state.revision+=1
	_fixture_touch(view,stale)
	check(runtime.commits==0 and host.gold==before and view._mails.size()==2,"new delivery refreshes instead of receiving an unseen reward")
	_fixture_touch(view,stale)
	check(runtime.commits==0,"stale release ignored")
	view._moved=24.0
	_fixture_touch(view,view.claim_button())
	check(runtime.commits==0,"drag cannot claim")
	view._moved=0.0
	var result: Dictionary=_fixture_touch(view,view.claim_button())
	check(result.get("ok",false) and runtime.commits==1 and host.gold==before+34 and view._mails.is_empty(),"fresh touch grants both once %s (commits %d, gold change %d, mails %d, version %d)" % [str(result),runtime.commits,host.gold-before,view._mails.size(),view._revision])
	if not runtime.saved.is_empty():
		runtime.state=JSON.parse_string(runtime.saved)
		check(runtime.validate(runtime.state).is_empty() and view._read().ok and view._mails.is_empty(),"no mail after receipt reload")
	host.gold=before
	host.queue_free()
	await process_frame
	await process_frame

# Pack path: use actual mounted buttons and viewport input instead of calling
# the claim functions. A missing button must fail the pack check.
func _tap_actual(window: Object, method: String, mail_id: int=0) -> void:
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Variant=node.get_meta("source_button")
		var callback: Callable=button._activation
		if not callback.is_valid() or callback.get_method()!=StringName(method) or not button._input_available():continue
		if mail_id>0 and int(callback.get_bound_arguments()[0])!=mail_id:continue
		var area: Control=button._input_area
		var at: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
		for pressed: bool in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.index=3
			event.position=at
			event.pressed=pressed
			root.push_input(event,true)
			await process_frame
		await process_frame
		return
	check(false,"mounted button missing "+method)

func _run() -> void:
	_pack_free()
	if not PRESENCE.definitions():await _main_fixture()
	var ran: bool=false
	var required: bool=Array(OS.get_cmdline_user_args()).any(func(value: String) -> bool: return value.begins_with("--source523-pack="))
	if PRESENCE.definitions():
		var world: Node=load("res://Main.tscn").instantiate()
		root.add_child(world)
		check(QA.enter_game(world),"actual Main entry")
		await QA.wait_for_aden_source(self,world)
		world.save_timer=-100000
		var hud: Node=world.hud
		var controller: Object=hud.original_main_ui_controller
		var runtime: Object=world.unconfirmed523
		if controller!=null or required:
			runtime.state.domains["mailbox"]=runtime.domains.mailbox.initial_state()
			hud.open_post()
			for i: int in range(3):await process_frame
			var window: Object=controller.feature_window("post") if controller!=null else null
			ran=window!=null and window.is_open()
			check(ran,"the 우편함 menu opens the original PostScene: "+str(hud.original_main_ui_status.get("post_window",{})).left(300))
			if ran:
				check(int(window.last_result.get("filled",{}).get("mails",-1))==0,"an empty mailbox shows 받은 편지가 없습니다")
				var box: Object=runtime.domains.mailbox
				var mailed: Dictionary=box.deposit(runtime.state.domains["mailbox"],"패스","보상 1",[{"kind":"item","id":ITEM,"amount":3}],"test:1",runtime.now())
				mailed=box.deposit(mailed.state,"패스","보상 2",[{"kind":"item","id":ITEM,"amount":2},{"kind":"blessing","id":0,"amount":200}],"test:2",runtime.now())
				runtime.state.domains["mailbox"]=mailed.state
				window.close()
				hud.open_post()
				for i: int in range(3):await process_frame
				var filled: Dictionary=window.last_result.get("filled",{})
				check(int(filled.get("mails",0))==2 and int(filled.get("mounted",0))==2 and int(filled.get("pictures",0))==3,"two item pictures and the original blessing picture: "+str(filled))
				var before: int=_stock(world)
				var blessing: int=int(world.ain_service.export_state().get("blessing",0))
				var revision: int=int(runtime.state.revision)
				await _tap_actual(window,"_close_requested")
				check(not window.is_open() and _stock(world)==before and int(runtime.state.revision)==revision,"close without claiming")
				hud.open_post()
				for i: int in range(3):await process_frame
				await _tap_actual(window,"_claim",1)
				check(_stock(world)==before+3 and int(runtime.state.revision)==revision+1,"받 기 puts that mail's items in the bag (saved): %d -> %d" % [before,_stock(world)])
				check(runtime.mailbox_rows().mails.map(func(mail: Dictionary) -> int: return int(mail.id))==[2] and int(window.last_result.get("filled",{}).get("mails",0))==1,"the received mail leaves the mailbox and the window")
				await _tap_actual(window,"_claim_all")
				check(_stock(world)==before+5 and int(world.ain_service.export_state().get("blessing",0))>blessing and runtime.mailbox_rows().mails.is_empty(),"모두 받기 receives the rest")
				window.close()
				check(bool(window.last_release.get("released",false)),"closing returns the window's cache growth: "+str(window.last_release))
				hud.open_post()
				await process_frame
				check(window.is_open() and window._mails.is_empty() and _stock(world)==before+5,"reopen after collection remains empty")
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("POST_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 우편 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
