extends SceneTree
## The original 523 패스 window (source_main_pass_window.gd, Pass_All with
## Pass_Tab_SeasonPass) over the existing pass feature. Tier rewards keep the
## feature's current grant (runtime.execute pass_claim): no original text or
## table names a mailbox route for pass rewards (main session 2026-12-10).
## Pack-free: runtime.execute has no pass-to-mailbox route, the window lays
## out only the shown level state, and the HUD routes the 패스 menu cell
## (MainMenuUIButtons 116, row 2 column 3) to the window.
## With --source523-pack (actual Main): the KR1 season passes list as tabs
## with their 30 PassSystemLevel rows and daily missions (mounted the frame
## after the window opens); nothing is receivable before purchase (the
## feature's own rule); with recorded progress (base pass, experience) a
## tier's Btn_Accept and 패스 보상 받기 receive through the existing claim
## (no mail is created) and mark the tier received; closing returns the
## window's UI cache growth.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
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
	var runtime_text: String=FileAccess.get_file_as_string("res://scripts/unconfirmed523/runtime.gd")
	check(not runtime_text.contains("_mail_pass_rewards") and not runtime_text.contains("\"pass_claim\" and domains.has(\"mailbox\")"),"pass tier claims keep the existing grant (no mailbox route)")
	var window_text: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_pass_window.gd")
	check(window_text.contains("{\"visible\":true} if not reached else {\"exclude\":true}"),"a level row binds only its shown state group")
	check(not window_text.contains("\"미해석\"") and not window_text.contains("Nd_Lock/Label_Condition"),"no 미해석 line on the pass window (missions are complete / receivable / in progress)")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("\"source_dungeons\",\"attendance\",\"pass\",\"skill_card523\"") and hud_text.contains("\"pass\": open_pass()") and hud_text.contains("_open_original_feature(\"pass\")"),
		"the 패스 menu cell (MainMenuUIButtons 116: row 2, column 3) opens the original window")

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
				# Original pictures of non-item rewards (Reward.RewardIconID ->
				# Icon -> AssetView): the LV1 season pass buff, the mission
				# pass experience badge; the mission line is the goal's own text.
				check(not WINDOW._reward_picture(entry.tiers[0].rewards[false]).is_empty(),"the LV1 bonus reward shows its original icon")
				for _wait: int in range(3):await process_frame
				var quests: Array=window.current().quests.daily
				check(not quests.is_empty() and quests.all(func(q: Dictionary) -> bool: return int(q.reward_icon_asset_id)>0 and str(q.mission_text).contains(" ( ") and not str(q.mission_text).contains("미연결")),
					"each daily mission has the original exp badge and goal text: "+str(quests.map(func(q: Dictionary) -> String: return str(q.mission_text))).left(200))
				check(not WINDOW._asset_picture(int(quests[0].reward_icon_asset_id)).is_empty() if not quests.is_empty() else false,"the pass experience badge picture resolves")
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
				# Each receivable reward goes through the existing claim: received
				# ones are marked, a refused one keeps its tier and shows the
				# feature's own reason (some pass items are refused by the
				# existing bag rules). No mail is ever created.
				var received: int=0
				var consistent: bool=true
				for reward: Dictionary in ready:
					var revision: int=int(runtime.state.revision)
					var result: Dictionary=window._claim(reward.request.duplicate(true))
					var marked: bool=false
					for tier: Dictionary in window.current().tiers:
						if int(tier.level_id)==int(reward.request.level_id):marked=bool(tier.rewards[bool(reward.request.premium)].claimed)
					if result.get("ok",false):
						received+=1
						consistent=consistent and marked and int(runtime.state.revision)==revision+1
					else:
						consistent=consistent and not marked and int(runtime.state.revision)==revision and not str(result.get("error","")).is_empty()
				check(received>=1 and consistent,"Btn_Accept receives through the existing claim (received %d of %d; refusals keep the tier)" % [received,ready.size()])
				check(runtime.mailbox_rows().mails.is_empty(),"no pass reward is mailed")
				window.close()
				check(bool(window.last_release.get("released",false)),"closing returns the window's cache growth: "+str(window.last_release))
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("PASS_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 패스 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
