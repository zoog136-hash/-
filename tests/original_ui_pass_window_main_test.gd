extends SceneTree
## The original 523 패스 window (source_main_pass_window.gd, Pass_All with
## Pass_Tab_SeasonPass) over the existing pass feature, and pass tier rewards
## routed to the 우편함 (user decision 2026-12-10).
## Pack-free: runtime._mail_pass_rewards turns a tier claim's bag rewards
## (item, currency, blessing, experience) into one mail with a unique receipt
## and keeps the other kinds (bonus, pass experience) direct; the HUD routes
## the 패스 menu cell (MainMenuUIButtons 116, row 2 column 3) to the window.
## With --source523-pack (actual Main): the KR1 season passes list as tabs
## with their 30 PassSystemLevel rows and daily missions; nothing is
## receivable before purchase (the feature's own rule); with recorded
## progress (base pass, experience) a tier's Btn_Accept and 패스 보상 받기
## put its rewards in the mailbox (not the bag) and mark the tier received.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const MAILBOX=preload("res://scripts/unconfirmed523/mailbox_domain.gd")
const RUNTIME=preload("res://scripts/unconfirmed523/runtime.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_pass_window.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PASS_WINDOW_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _pack_free() -> void:
	var runtime=RUNTIME.new()
	var box=MAILBOX.new()
	runtime.domains={"mailbox":box}
	var next: Dictionary={"revision":7,"domains":{"mailbox":box.initial_state()}}
	var rewards: Array=[{"kind":"item","id":233,"amount":2},{"kind":"bonus","id":5,"amount":1},{"kind":"blessing","id":0,"amount":100}]
	var routed: Dictionary=runtime._mail_pass_rewards({"action":"pass_claim","pass_id":692,"level_id":9,"premium":true},rewards,next)
	check(routed.get("ok",false) and routed.mailed==[rewards[0],rewards[2]] and routed.direct==[rewards[1]],"bag rewards are mailed, a bonus stays direct: "+str(routed))
	var mails: Array=box.mails(next.domains.mailbox)
	check(mails.size()==1 and str(mails[0].from)=="패스" and str(mails[0].source)=="pass:692:9:true:r7" and mails[0].rewards.size()==2,"one mail per tier claim with a unique receipt: "+str(mails))
	var direct: Dictionary=runtime._mail_pass_rewards({"action":"pass_claim","pass_id":1,"level_id":1,"premium":false},[{"kind":"pass_exp","id":1,"amount":5}],next)
	check(direct.get("ok",false) and direct.mailed.is_empty() and box.mails(next.domains.mailbox).size()==1,"a claim with nothing to mail adds no mail")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("\"source_dungeons\",\"attendance\",\"pass\",\"skill_card523\"") and hud_text.contains("\"pass\": open_pass()") and hud_text.contains("_open_original_feature(\"pass\")"),
		"the 패스 menu cell (MainMenuUIButtons 116: row 2, column 3) opens the original window")
	var runtime_text: String=FileAccess.get_file_as_string("res://scripts/unconfirmed523/runtime.gd")
	check(runtime_text.contains("str(request.get(\"action\",\"\")) == \"pass_claim\" and domains.has(\"mailbox\")"),"only pass tier claims are routed to the mailbox (quests and purchases are unchanged)")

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
			hud.open_pass()
			for i: int in range(3):await process_frame
			var window: Object=controller.feature_window("pass") if controller!=null else null
			ran=window!=null and window.is_open()
			check(ran,"the 패스 menu opens the original Pass_All: "+str(hud.original_main_ui_status.get("pass_window",{})).left(300))
			if ran:
				var filled: Dictionary=window.last_result.get("filled",{})
				check(int(filled.get("passes",0))>=1 and int(filled.get("tiers",0))==30 and int(filled.get("missions",0))>0 and int(filled.get("mounted",0))>0,"the season passes list with 30 levels and missions: "+str(filled))
				var entry: Dictionary=window.current()
				var bought: bool=bool(entry.base)
				check(bought or WINDOW.receivable(entry).is_empty(),"nothing is receivable before the pass is bought (the feature's rule)")
				# Recorded progress: the base pass and enough experience for three tiers.
				var events: Object=runtime.domains.events
				var pass_id: int=int(entry.id)
				var progress: Dictionary=events._pass_progress(runtime.state.domains.events,pass_id,runtime.context())
				progress.base=true
				progress.experience=int(entry.tiers[2].experience)
				runtime.state.domains.events.passes[str(pass_id)]=progress
				runtime.state.domains.mailbox=runtime.domains.mailbox.initial_state()
				window.close()
				hud.open_pass()
				for i: int in range(3):await process_frame
				window.selected=window._passes.find(window._passes.filter(func(p: Dictionary) -> bool: return int(p.id)==pass_id)[0])
				window._stage()
				entry=window.current()
				var ready: Array=WINDOW.receivable(entry)
				check(ready.size()>=2,"recorded progress makes reached base tiers receivable: %d" % ready.size())
				if not ready.is_empty():
					var inventory: Dictionary=world.inventory.duplicate(true)
					# A tier whose reward is an item (LV1 is a pass bonus, applied at once).
					var items: Array=ready.filter(func(reward: Dictionary) -> bool: return int(reward.item_class_id)>0)
					var first: Dictionary=items[0] if not items.is_empty() else ready[0]
					var claimed: Dictionary=window._claim(first.request.duplicate(true))
					var mails: Array=runtime.mailbox_rows().mails
					check(claimed.get("ok",false) and mails.size()==1 and str(mails[0].from)=="패스","a tier's Btn_Accept sends its rewards to the mailbox: "+str(claimed.get("error",""))+" "+str(mails).left(200))
					check(world.inventory==inventory or not first.get("item_class_id",0),"the tier's item does not go to the bag directly")
					var after: Dictionary=window.current()
					var tier_claimed: bool=false
					for tier: Dictionary in after.tiers:
						if int(tier.level_id)==int(first.request.level_id):tier_claimed=bool(tier.rewards[false].claimed)
					check(tier_claimed,"the tier shows as received")
					# Item (2), experience (1), Einasad (5) and gem (6) rewards are mailed.
					var mailable: int=WINDOW.receivable(window.current()).filter(func(reward: Dictionary) -> bool: return int(reward.reward_type) in [1,2,5,6]).size()
					var rest: Dictionary=window._receive_all()
					check(rest.get("ok",false) and runtime.mailbox_rows().mails.size()==1+mailable and WINDOW.receivable(window.current()).is_empty(),"패스 보상 받기 mails every other receivable tier: %s mails=%d expected=%d" % [str(rest),runtime.mailbox_rows().mails.size(),1+mailable])
				window.close()
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("PASS_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 패스 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
