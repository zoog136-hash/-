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

func _run() -> void:
	_pack_free()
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
			runtime.state.domains.mailbox=runtime.domains.mailbox.initial_state()
			hud.open_post()
			for i: int in range(3):await process_frame
			var window: Object=controller.feature_window("post") if controller!=null else null
			ran=window!=null and window.is_open()
			check(ran,"the 우편함 menu opens the original PostScene: "+str(hud.original_main_ui_status.get("post_window",{})).left(300))
			if ran:
				check(int(window.last_result.get("filled",{}).get("mails",-1))==0,"an empty mailbox shows 받은 편지가 없습니다")
				var box: Object=runtime.domains.mailbox
				var mailed: Dictionary=box.deposit(runtime.state.domains.mailbox,"패스","보상 1",[{"kind":"item","id":ITEM,"amount":3}],"test:1",runtime.now())
				mailed=box.deposit(mailed.state,"패스","보상 2",[{"kind":"item","id":ITEM,"amount":2},{"kind":"blessing","id":0,"amount":200}],"test:2",runtime.now())
				runtime.state.domains.mailbox=mailed.state
				window.close()
				hud.open_post()
				for i: int in range(3):await process_frame
				var filled: Dictionary=window.last_result.get("filled",{})
				check(int(filled.get("mails",0))==2 and int(filled.get("mounted",0))==2 and int(filled.get("pictures",0))==2,"two mails list with their original item pictures: "+str(filled))
				var before: int=_stock(world)
				var blessing: int=int(world.ain_service.export_state().get("blessing",0))
				var revision: int=int(runtime.state.revision)
				var one: Dictionary=window._claim(1)
				check(one.get("ok",false) and _stock(world)==before+3 and int(runtime.state.revision)==revision+1,"받 기 puts that mail's items in the bag (saved): %s %d -> %d" % [str(one.get("error","")),before,_stock(world)])
				check(runtime.mailbox_rows().mails.map(func(mail: Dictionary) -> int: return int(mail.id))==[2] and int(window.last_result.get("filled",{}).get("mails",0))==1,"the received mail leaves the mailbox and the window")
				var rest: Dictionary=window._claim_all()
				check(rest.get("ok",false) and _stock(world)==before+5 and int(world.ain_service.export_state().get("blessing",0))>blessing and runtime.mailbox_rows().mails.is_empty(),"모두 받기 receives the rest")
				window.close()
				check(bool(window.last_release.get("released",false)),"closing returns the window's cache growth: "+str(window.last_release))
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("POST_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 우편 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
