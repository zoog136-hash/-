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
	check(WINDOW._price_text({"id":1,"amount":3000000})=="아데나 3,000,000" and WINDOW._price_text({"id":4,"amount":3000})=="다이아 3,000","a price names its currency")
	check(WINDOW._batch_notice(0,"")=="획득 가능한 보상이 없습니다.","empty batch")
	check(WINDOW._batch_notice(0,"거절")=="거절","first refusal")
	check(WINDOW._batch_notice(2,"")=="패스 보상 2개를 받았습니다","full batch")
	check(WINDOW._batch_notice(1,"거절").contains("1개") and WINDOW._batch_notice(1,"거절").ends_with("거절"),"partial receipt preserves refusal")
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
	var batch: bool="--batch-touch" in OS.get_cmdline_user_args()
	if batch:root.size=Vector2i(1280,720)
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
				check(not ready.is_empty(),"recorded progress makes reached base tiers receivable: %d" % ready.size())
				# A reached row is authored transparent; its own animation shows it.
				# The buyer without the premium pass gets one 받기 (Fx_OnLock).
				var shown: Array=_reached_rows(window._scene)
				check(shown.size()>=2 and shown.all(func(row: Array) -> bool: return row[0]==255 and row[1]<=1),"reached levels are drawn, without a premium 받기: "+str(shown))
				check(shown.any(func(row: Array) -> bool: return row[1]==1),"a receivable level shows its 받기 button: "+str(shown))
				var badges: Array=window._scene.find_children("Nd_Progress","Node2D",true,false).filter(func(node: Node) -> bool: return node.get_meta("original_ui_source",{}).get("scene")=="UI/Pass/Pass_Slot_Level.csb" and node.is_visible_in_tree())
				check(not badges.is_empty() and badges.all(func(node: Node) -> bool: return int(node.get_meta("source_rgba")[3])==255),"the reached levels show their number: %d" % badges.size())
				# Each receivable reward goes through the existing claim: received
				# ones are marked, a refused one keeps its tier and shows the
				# feature's own reason (some pass items are refused by the
				# existing bag rules). No mail is ever created.
				_receipt_in_place(window)
				if batch:
					await _batch_touch(window,hud,runtime,ready)
				else:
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
	if batch:check(ran,"batch touch requires original Main")
	print("PASS_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 패스 window on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A mission tab press and a receipt keep the window's scene: only the tab, and
## the level rows that differ, are built again.
func _receipt_in_place(window: Object) -> void:
	var scene: Node=window._scene
	var prices: Array=window._passes.map(func(entry: Dictionary) -> bool:return [false,true].all(func(premium: bool) -> bool:return not entry.purchases[premium].price.get("ok",false) or WINDOW.CURRENCY_NAMES.has(int(entry.purchases[premium].price.id))))
	check(not prices.has(false),"every pass price is a named currency")
	window._mission_tab("season")
	check(window._scene==scene and window.mission_tab=="season","시즌 미션 changes the tab only")
	window._mission_tab("daily")
	var view: Dictionary=window._scrolls[window._list(scene,window._out,"Nd_Pass/ListView").key]
	var rows: Dictionary=view.mounted.duplicate()
	var tiers: Array=window.current().tiers.duplicate(true)
	tiers[1].rewards[false].claimed=not bool(tiers[1].rewards[false].claimed)
	window._mounted.tiers=tiers
	check(window._update_in_place() and window._scene==scene and view.mounted[0]==rows[0] and view.mounted[2]==rows[2] and view.mounted[1]!=rows[1],"a changed level is the only row built again")

## [Nd_Progress opacity, drawn 받기 buttons] of every mounted reached level.
func _reached_rows(from: Node) -> Array:
	var rows: Array=[]
	for node: Node in from.find_children("Nd_Progress","Node2D",true,false):
		if node.get_meta("original_ui_source",{}).get("scene")!=WINDOW.LEVEL_ROW or not (node as Node2D).is_visible_in_tree():continue
		var buttons: Array=node.find_children("Btn_Accept","Node2D",true,false).filter(func(button: Node) -> bool: return button.is_visible_in_tree() and int(button.get_meta("source_rgba")[3])==255)
		rows.append([int(node.get_meta("source_rgba")[3]),buttons.size()])
	return rows

# Opt-in with --source523-pack and --batch-touch on a fresh single-character
# profile. The 523 fixture grants the level 1 buff; the level 2 item 366952 was
# removed, so it is not offered and does not hold back the tiers after it.
func _batch_touch(window: Object,hud: Node,runtime: Object,ready: Array) -> void:
	if ready.is_empty():return
	check(int(ready[0].reward_id)==434994 and ready.all(func(reward: Dictionary) -> bool:return int(reward.item_class_id)!=366952),"the removed item is not offered")
	var revision: int=int(runtime.state.revision)
	await _tap_batch(window)
	check(int(runtime.state.revision)==revision+ready.size() and WINDOW.receivable(window.current()).is_empty(),"every offered reward is committed once")
	check(hud.message_label.text.contains("%d개를 받았습니다" % ready.size()),"the batch says how many arrived: "+hud.message_label.text)
	await _tap_batch(window)
	check(int(runtime.state.revision)==revision+ready.size() and hud.message_label.text=="획득 가능한 보상이 없습니다.","retry does not grant twice")

func _tap_batch(window: Object) -> void:
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Variant=node.get_meta("source_button")
		var callback: Callable=button._activation
		if not callback.is_valid() or callback.get_method()!=&"_receive_all" or not button._input_available():continue
		var area: Control=button._input_area
		var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
		check(root.get_visible_rect().has_point(point),"visible receive-all button")
		for pressed: bool in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.index=3
			event.position=point
			event.pressed=pressed
			root.push_input(event,true)
			await process_frame
		await process_frame
		return
	check(false,"receive-all button unavailable")
