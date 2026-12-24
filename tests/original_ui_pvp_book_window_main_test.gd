extends SceneTree
## PvP 도감 over the AI users: ai_user_state records the player's kills of
## and deaths to AI users (pvp_book, newest last, at most BOOK_LIMIT), a death
## leaves the existing grudge that lists the killer as a 복수 target, and an
## older save without pvp_book still loads. The window
## (source_main_pvp_book_window.gd, PVPBookScene) lists them.
## Pack-free: the records, revenge targets, the save round trip and the menu
## cell (MainMenuUIButtons 196, row 4 column 1).
## With --source523-pack (actual Main): the menu opens PVPBookScene; the
## PVP 기록 tab lists the recorded kill and death newest first, 처치 / 사망
## filter it; the 복수 요청 tab lists the AI user that killed the player.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_BOOK_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _seed(state: Object, base: int=1765000000) -> Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=7
	# 60: the original PVP기록 counts victims of level 45+ (pvp_ranking.gd).
	var victim: Dictionary=state.create_member(60,rng)
	var killer: Dictionary=state.create_member(60,rng)
	state.now_override=base
	state.on_kill(STATE.PLAYER,str(victim.id),int(victim.level))
	state.now_override=base+600
	state.on_kill(str(killer.id),STATE.PLAYER,60)
	return [victim,killer]

func _pack_free() -> void:
	var state=STATE.new()
	var seeded: Array=_seed(state)
	var records: Array=state.pvp_records()
	check(records.size()==2 and str(records[0].kind)=="death" and str(records[0].id)==str(seeded[1].id) and str(records[1].kind)=="kill" and str(records[1].id)==str(seeded[0].id),
		"the player's kill and death against AI users are recorded, newest first: "+str(records))
	check(str(records[1].name)==str(seeded[0].name) and int(records[1].at)==1765000000,"a record keeps the AI user's name and the time")
	var revenge: Array=state.revenge_targets()
	check(revenge.size()==1 and str(revenge[0].id)==str(seeded[1].id) and int(revenge[0].at)==1765000600,"the AI user that killed the player is a 복수 target: "+str(revenge))
	state.on_kill("monster",STATE.PLAYER,60)
	check(state.pvp_records().size()==2,"a monster kill is not a PvP record")
	var restored=STATE.new()
	restored.now_override=1765000700
	restored.import_state(state.export_state())
	check(restored.pvp_records()==state.pvp_records(),"records survive the save round trip")
	var old: Dictionary=state.export_state()
	old.erase("pvp_book")
	var older=STATE.new()
	older.import_state(old)
	check(older.pvp_records().is_empty() and older.state.roster.size()==2,"a save from before the PvP 도감 still loads")
	# The same victim counts once per 5 minutes.
	for i: int in range(STATE.BOOK_LIMIT+5):
		state.now_override+=300
		state.on_kill(STATE.PLAYER,str(seeded[0].id),60)
	check(state.pvp_records().size()==STATE.BOOK_LIMIT,"at most BOOK_LIMIT records are kept")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("\"pvp_book\",\"refine523\",\"post\"") and hud_text.contains("\"pvp_book\": open_pvp_book()") and hud_text.contains("_open_original_feature(\"pvp_book\")"),
		"the PvP 도감 menu cell (MainMenuUIButtons 196: row 4, column 1) opens the original window")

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
		if controller!=null or required:
			var state: Object=world.ai_users.state
			state.state.pvp_book=[]
			var seeded: Array=_seed(state,int(Time.get_unix_time_from_system())-600)
			state.now_override=-1
			hud.open_pvp_book()
			for i: int in range(3):await process_frame
			var window: Object=controller.feature_window("pvp_book") if controller!=null else null
			ran=window!=null and window.is_open()
			check(ran,"the PvP 도감 menu opens the original PVPBookScene: "+str(hud.original_main_ui_status.get("pvp_book_window",{})).left(300))
			if ran:
				var filled: Dictionary=window.last_result.get("filled",{})
				check(str(filled.get("tab",""))=="record" and int(filled.get("rows",0))==2 and int(filled.get("mounted",0))==2,"PVP 기록 lists the kill and the death: "+str(filled))
				window._filter("kill")
				check(int(window.last_result.get("filled",{}).get("rows",0))==1,"처치 shows the kill only")
				window._filter("death")
				check(int(window.last_result.get("filled",{}).get("rows",0))==1,"사망 shows the death only")
				window._tab("revenge")
				var revenge: Dictionary=window.last_result.get("filled",{})
				check(str(revenge.get("tab",""))=="revenge" and int(revenge.get("rows",0))>=1,"복수 요청 lists the AI user that killed the player: "+str(revenge))
				window.close()
				check(bool(window.last_release.get("released",false)),"closing returns the window's cache growth: "+str(window.last_release))
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("PVP_BOOK_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original PvP 도감 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
