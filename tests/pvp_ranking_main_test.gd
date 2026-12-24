extends SceneTree
## PVP 랭킹 on actual Main with the original 523 pack (without it: only that
## nothing is ranked). The band table equals the original PVPRank / Bonus rows
## and the bound texts the original text rows; the PVP북 lists the ranks, the
## own row, both times, the row popup and the help tabs by real touches; the
## Wednesday boundary gives the 랭커 버프: PVP reduction, free recoveries and
## the weapon critical against an AI user only. A 24-user save grows to the
## population of 100 with the field unchanged, and the window lists 100 ranks;
## the same for a real start of Main on such a save file.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const SOURCE=preload("res://scripts/ai_users/rank_source523.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const BOOK=preload("res://scripts/ui/original_ui/source_main_pvp_book_window.gd")
const HELP=preload("res://scripts/ui/original_ui/source_main_pvp_help_window.gd")
## Wednesday 2026-12-23 05:00 KST.
const WEDNESDAY=1797969600
var checks: int=0
var failures: Array[String]=[]
var world: Node
## The profile's save as it was: a later check may share the profile.
var _save_file: String=""
var _save_before: PackedByteArray=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_RANKING_MAIN_FAIL: ",label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame

func _touch(at: Vector2, pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.position=at
	event.pressed=pressed
	root.push_input(event,true)

func _tap_at(at: Vector2) -> void:
	_touch(at,true)
	await process_frame
	_touch(at,false)
	await frames()

func _drag(at: Vector2, by: Vector2) -> void:
	_touch(at,true)
	await process_frame
	for i: int in range(4):
		var drag:=InputEventScreenDrag.new()
		drag.position=at+by*float(i+1)/4.0
		drag.relative=by/4.0
		root.push_input(drag,true)
		await process_frame
	_touch(at+by,false)
	await frames()

func _node(window: Object, scene: Node2D, out: Dictionary, path: String) -> Node2D:
	var located: Dictionary=window._locate(scene,out,path)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func _tap(window: Object, scene: Node2D, out: Dictionary, path: String) -> void:
	var node: Node2D=_node(window,scene,out,path)
	if not check(node!=null and node.has_meta("source_button"),"a button at "+path):return
	var area: Control=node.get_meta("source_button")._input_area
	await _tap_at(area.get_global_transform_with_canvas()*(area.size*0.5))

## A node of the window, or of its detail popup's own scene.
func _part(window: Object, path: String) -> Node2D:
	if not path.begins_with(BOOK.POPUP):return _node(window,window._scene,window._out,path)
	return _node(window,window._popup.scene,window._popup.out,path) if not window._popup.is_empty() else null

func _text(window: Object, path: String) -> String:
	var node: Node2D=_part(window,path)
	return "\n".join(node.get_meta("source_text").source_lines) if node!=null and node.has_meta("source_text") else ""

func _shown(window: Object, path: String) -> bool:
	var node: Node2D=_part(window,path)
	return node!=null and node.is_visible_in_tree()

func _shot(name: String) -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--dir="):
			await frames(12)
			await RenderingServer.frame_post_draw
			var picture: Image=root.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.save_png(value.trim_prefix("--dir=").path_join(name+".png"))

func _tables() -> void:
	var source: Dictionary=SOURCE.tables()
	check(source.get("refresh_seconds")==300 and source.get("count")==100 and source.bands.size()==9,"ConstantData and nine bands")
	var expected: Array=[[1,1,10911,10,5,3],[2,2,10921,7,4,3],[3,3,10931,5,3,3],[4,4,10941,4,2,3],[5,5,10951,4,2,3],[6,10,10961,3,2,3],[11,20,10971,2,1,2],[21,30,10981,1,1,2],[31,100,10991,1,0,1]]
	for i: int in range(9):
		var band: Dictionary=source.bands[i]
		var want: Array=expected[i]
		check([band.min,band.max,band.buff_id]==want.slice(0,3) and band.values.get("pvp_damage_reduction",0)==want[4] and band.values.get("free_exp_restoration",0)==want[5]
			and band.values.get("pvp_weapon_critical",0)==want[3] and "PVP 무기 크리티컬 확률 %d%%" % want[3] in band.lines and band.unapplied.is_empty() and band.name=="[PVP북] 랭커 버프 %d" % (i+1),"band %d: %s" % [i+1,str(band.lines)])
	check("PVP 대미지 리덕션 +5" in source.bands[0].lines and "경험치 일일 무료복구 +3" in source.bands[0].lines,"the original names, signs and units: "+str(source.bands[0].lines))
	var texts: Dictionary={}
	for row: Dictionary in ROWS.rows("UIStaticTextData_Korean"):texts[str(row.TextDesc)]=str(row.Text).replace("\r\n","\n")
	for name: String in HELP.SCORE_TEXT:
		check(texts.get("PVPBOOK_POPUP_HELPBOX\\ND_HELP\\SCROLLVIEW\\ND_TEXT_B\\"+name.to_upper(),"")==HELP.SCORE_TEXT[name],"the original rule text "+name)
	check(texts.get("PVPBOOK_ALL\\LABEL_TIME")==BOOK.RESET_TEXT % "00:00:00","the original reset text")
	check(str(ROWS.row("UITextData_Korean",15191).Description)==BOOK.UPDATE_TEXT.replace("%s","{0}"),"the original refresh text")

func _fight(state: Object, a: String, b: String) -> Dictionary:
	state.on_attack(a,b)
	state.on_attack(b,a)
	return state.on_kill(a,b,60)

func _window(state: Object) -> void:
	var hud: Node=world.hud
	hud.open_pvp_book()
	await frames()
	var window: Object=hud.original_main_ui_controller.feature_window("pvp_book")
	if not check(window!=null and window.is_open(),"the PVP북 opens: "+str(hud.original_main_ui_status.get("pvp_book_window",{})).left(300)):return
	var a: String=BOOK.A
	check(_shown(window,a+"Nd_PVPRanking/Nd_Notice") and _shown(window,a+"PVPBook_List_Ranking/Panel/Image_0"),"without scores: the original notice and no own rank")
	await _shot("1_empty")
	# The player kills eight, five others one each; AI 1 kills the player.
	var ids: Array=state.state.roster.keys()
	for id: String in ids:state.state.roster[id].clan=""
	for i: int in range(8):_fight(state,"player",ids[i])
	for i: int in range(5):
		state.now_override+=301
		_fight(state,ids[8+i],ids[13+i])
	state.now_override+=301
	_fight(state,ids[8],"player")
	check(window._scene!=null and state.ranking.score("player")==67,"scores follow the kills at once: "+str(state.ranking.scores))
	state.now_override+=301
	var staged: Node=window._scene
	window._tick()
	await frames()
	check(window._scene==staged and int(window.last_result.filled.rows)==9,"the refresh and the new records are written into the mounted window: "+str(window.last_result.filled))
	var ranked: Dictionary=window.last_result.filled.ranking
	check(int(ranked.rows)==6 and state.ranking.rank("player")==1,"the due refresh lists the six scores: "+str(ranked))
	check(_shown(window,a+"PVPBook_List_Ranking/Panel/Image_1") and not _shown(window,a+"PVPBook_List_Ranking/Panel/BitmapFontLabel"),"the own row has the first medal")
	check(_text(window,a+"PVPBook_List_Ranking/Panel/Label_PVPCount")=="67","the own score")
	var left: int=state.ranking.refresh_left(state.now())
	check(_text(window,a+"Nd_PVPRanking/Nd_TitleBar/Label_Update")=="PVP점수 갱신 : %02d:%02d" % [left/60,left%60],"the refresh time: "+_text(window,a+"Nd_PVPRanking/Nd_TitleBar/Label_Update"))
	check(_text(window,a+"Label_Time").begins_with("랭킹 초기화 남은 시간 : 6일 "),"the reset time: "+_text(window,a+"Label_Time"))
	await _shot("2_ranking")
	var key: String=""
	for name: String in window._scrolls:
		if name.contains("Nd_PVPRanking"):key=name
	var view: Dictionary=window._scrolls[key]
	var top: Node2D=view.mounted[1]
	var middle: Vector2=top.get_global_transform_with_canvas()*Vector2.ZERO
	await _tap_at(middle)
	check(window._detail==state.ranking.order[1][0],"a touched row opens its detail: "+window._detail)
	var popup: String=BOOK.POPUP
	check(_shown(window,BOOK.DETAIL+"Nd_Count_User") and not _shown(window,BOOK.DETAIL+"Nd_Count_OneSelf") and _shown(window,BOOK.DETAIL+"Image_2"),"another user's popup: one score, the second medal")
	check(_text(window,popup+"Nd_Benefit/Label_Buff")=="적용 중인 랭커 버프가 없습니다.","no buff in the first week")
	check(window._scene==staged,"the popup is put over the mounted window")
	# The rows, tabs, filters and ? behind it get no touch.
	var lower: Vector2=view.mounted[4].get_global_transform_with_canvas()*Vector2.ZERO
	await _tap_at(lower)
	for path: String in ["PVPBook_List_Ranking/Panel/Button","PVPBook_Tab_Record/CheckBox_Menu/Btn_Kill_Off","Nd_TabMenu/Btn_PvpHelp_Off","Btn_HelpBox"]:await _tap(window,window._scene,window._out,a+path)
	check(window._detail==state.ranking.order[1][0] and window._scene==staged and window.is_open() and window.tab=="record" and window.filter=="all" and (window._help==null or not window._help.is_open()),"the popup keeps touches from the window behind it: "+window._detail)
	var rest: float=view.value
	await _drag(lower,Vector2(0,-60))
	check(view.value==rest,"and drags from its list")
	await _shot("3_popup_user")
	await _tap(window,window._popup.scene,window._popup.out,popup+"Btn_Close")
	check(window._detail.is_empty() and not _shown(window,BOOK.DETAIL+"Nd_Count_User"),"확인 closes the detail")
	# The second passes the first: its row stays and shows the other user.
	var first: String=state.ranking.order[0][0]
	var second: String=state.ranking.order[1][0]
	var second_score: int=state.ranking.score(second)
	state.ranking._set_score(second,state.ranking.score(first)+1)
	var own_after: int=state.ranking.score("player")
	state.now_override+=301
	window._tick()
	await frames()
	check(window._scene==staged and view.mounted[1]==top and state.ranking.order[0][0]==second,"the order changes in the mounted rows")
	for i: int in view.mounted:
		var row_id: String=state.ranking.order[i][0]
		var shown_row: Dictionary=view.mounted[i].get_meta("pvp_book_row")
		var name_node: Node2D=_node(window,view.mounted[i],shown_row.out,"Panel/Label_Name")
		var score_node: Node2D=_node(window,view.mounted[i],shown_row.out,"Panel/Label_PVPCount")
		check("\n".join(name_node.get_meta("source_text").source_lines)==str(window._who(row_id).name) and "\n".join(score_node.get_meta("source_text").source_lines)==str(state.ranking.score(row_id)),"row %d shows its user" % (i+1))
	check(_shown(window,a+"PVPBook_List_Ranking/Panel/Image_2") and not _shown(window,a+"PVPBook_List_Ranking/Panel/Image_1") and own_after==67,"the own row has the second medal")
	await _tap_at(middle)
	check(window._detail==first,"the touched row opens the user that is in it now: "+window._detail)
	await _tap(window,window._popup.scene,window._popup.out,popup+"Btn_Close")
	# A name with a glyph the original font lacks, between two others.
	var second_name: String=str(state.member(second).name)
	var own_name: String=world.character_display_name
	world.character_display_name="漢龍é"
	for id: String in [second,"player",second]:
		window._rank_tap(id)
		check(window._detail==id and _shown(window,BOOK.DETAIL+"Label_Name") and _text(window,BOOK.DETAIL+"Label_Name")==str(window._who(id).name),"the detail of "+str(window._who(id).name)+": "+_text(window,BOOK.DETAIL+"Label_Name"))
	check(_part(window,BOOK.DETAIL+"Label_Name").get_meta("source_text").original_font!=BOOK.FALLBACK_FONT,"the next name has the original font again")
	window._rank_tap("")
	world.character_display_name=own_name
	state.member(second).name="龍"
	check(window._refresh_shown() and window._scene==staged,"a row takes such a name")
	state.member(second).name=second_name
	check(window._refresh_shown() and window._scene==staged,"and a plain one again")
	# A record that changes no score is listed too.
	var listed: int=int(window.last_result.filled.rows)
	state.state.pvp_book.append(state.state.pvp_book[-1].merged({"at":state.now()},true))
	window._tick()
	check(int(window.last_result.filled.rows)==listed+1 and window._scene==staged,"a new record alone is listed")
	state.state.pvp_book.pop_back()
	# Back to the scores of the fights.
	state.ranking._set_score(second,second_score)
	state.now_override+=301
	window._tick()
	await frames()
	await _tap(window,window._scene,window._out,a+"PVPBook_List_Ranking/Panel/Button")
	check(_shown(window,BOOK.DETAIL+"Nd_Count_OneSelf") and not _shown(window,BOOK.DETAIL+"Nd_Count_User") and _text(window,popup+"Nd_Score/Nd_ResultMessage/Label_KillCount")==str(int(state.state.player.pvp_kills)),"the own popup: 현재점수, 랭킹점수, 전적")
	await _tap(window,window._popup.scene,window._popup.out,popup+"Btn_Close")
	await _tap(window,window._scene,window._out,a+"PVPBook_Tab_Record/CheckBox_Menu/Btn_Help_Off")
	check(window.filter=="help" and int(window.last_result.filled.rows)==0,"the 도움 filter")
	# The four original filters, evenly spaced: no hole in the row.
	var row: Array=[]
	for name: String in ["All","Kill","Help","Death"]:
		var shown: Array=["On","Off"].filter(func(side: String) -> bool:return _shown(window,a+"PVPBook_Tab_Record/CheckBox_Menu/Btn_%s_%s" % [name,side]))
		if check(shown.size()==1,"one picture of the filter "+name):row.append(_node(window,window._scene,window._out,a+"PVPBook_Tab_Record/CheckBox_Menu/Btn_%s_%s" % [name,shown[0]]).get_global_transform_with_canvas().origin.x)
	if row.size()==4:check(row[1]>row[0] and absf((row[2]-row[1])-(row[1]-row[0]))<12.0 and absf((row[3]-row[2])-(row[1]-row[0]))<12.0,"the filter row has no gap: "+str(row))
	await _tap(window,window._scene,window._out,a+"PVPBook_Tab_Record/CheckBox_Menu/Btn_Death_Off")
	check(window.filter=="death" and int(window.last_result.filled.rows)==1,"the 사망 filter after it")
	await _tap(window,window._scene,window._out,a+"PVPBook_Tab_Record/CheckBox_Menu/Btn_Help_Off")
	await _tap(window,window._scene,window._out,a+"Btn_HelpBox")
	var help: Object=window._help
	if check(help!=null and help.is_open() and help.last_result.filled.tab=="rules","? opens the rules: "+str(help.last_result if help!=null else {})):
		await _shot("4_rules")
		var centre: Vector2=Vector2(1000,460)
		await _drag(centre,Vector2(0,-400))
		check(help.is_open() and help._scrolls.rules.value==help._scrolls.rules.min and help._scrolls.rules.min<0.0,"the rules scroll to their end")
		await _shot("5_rules_end")
		var tabs: Node2D
		for child: Node in help._scene.get_children():
			if child.has_method("project_player") and child.source_member==HELP.HELP:tabs=child
		var out: Dictionary={}
		help._bind(HELP.HELP,"",[],{},out)
		await _tap(help,tabs,out,"Tab/Btn_Benefit_Off")
		check(help.benefit and int(help.last_result.filled.get("rows",0))==26,"the benefit table has every original bonus: "+str(help.last_result))
		await _shot("6_benefit")
		await _drag(centre,Vector2(0,-600))
		check(help._scrolls[help._list_key].value==help._scrolls[help._list_key].min and help._scrolls[help._list_key].min<0.0,"the benefit table scrolls to rank 100")
		await _shot("6_benefit_end")
		await _tap_at(Vector2(200,460))
		check(not help.is_open() and window.is_open(),"a touch outside closes the help only")
	window._tab("revenge")
	check(_shown(window,a+"Nd_PVPRanking"),"the ranking stays on the 복수 요청 tab")
	await _shot("7_revenge")

func _buff(state: Object) -> void:
	var hud: Node=world.hud
	var critical: int=world._player_critical_rate("melee")
	var reduction: float=world._pvp_stat("pvp_damage_reduction")
	var hit: int=world._pve_damage_after_item_buffs(1000,0.0,"melee",true)
	var monster_hit: int=world._pve_damage_after_item_buffs(1000,0.0,"melee",false)
	var free: int=world.death_recovery.free_limit()
	check(not world._combined_active_buffs().has("[PVP북] 랭커 버프 1"),"no ranker buff before the boundary")
	# Two AI users already on the field cross the boundary: rank 2 and unranked.
	var live: String=state.ranking.order[1][0]
	var other: String=state.state.roster.keys().filter(func(id: String) -> bool:return state.ranking.score(id)==0)[0]
	var bases: Dictionary={}
	# The village has no room for the usual spawns: a filled field, so tick keeps these.
	world.ai_users._populate_pending=false
	world.ai_users._populated=true
	for id: String in [live,other]:
		var placed: Variant=world.ai_users.actors[id] if world.ai_users.actors.has(id) else _place(id)
		if not check(placed!=null and placed.pvp_reduction==world.ai_users.stats_for(_unranked(state,id)).pvp_reduction,"an AI user on the field without a band: "+id):return
		bases[id]=placed.pvp_reduction
		placed.process_mode=Node.PROCESS_MODE_DISABLED
	var monster: TwilightMonster=world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"시험 몬스터","lv":60,"hp":999999,"ac":0,"mr":0,"atk":1},world.player,world,null)
	monster.process_mode=Node.PROCESS_MODE_DISABLED
	var target: TwilightMonster=world.ai_users.actors[other]
	var plain: Dictionary={}
	for victim: TwilightMonster in [target,monster]:
		for kind: String in ["melee","ranged","magic"]:plain[[victim,kind]]=_chances(victim,kind)
	state.now_override=WEDNESDAY+RANK_WEEK
	check(_stats_published(),"a new band publishes the stats")
	for kind: String in ["melee","ranged","magic"]:
		var before: Array=plain[[target,kind]]
		var now: Array=_chances(target,kind)
		var more: float=0.0 if kind=="magic" else 0.1
		check(is_equal_approx(now[0],before[0]+more),"a normal %s hit on an AI user: %.2f -> %.2f" % [kind,before[0],now[0]])
		check(now[1]==before[1] if more==0.0 else now[1]-before[1]>=60 and now[1]-before[1]<=140,"a %s skill on an AI user: %d -> %d of 1000" % [kind,before[1],now[1]])
		check(_chances(monster,kind)==plain[[monster,kind]],"a %s hit on a monster is unchanged" % kind)
	var from: int=Time.get_ticks_usec()
	for i: int in range(1000):world._pvp_weapon_critical(target,"melee")
	var cost: float=float(Time.get_ticks_usec()-from)/1000.0
	print("PVP_CRITICAL_COST_US ",cost)
	check(cost<20.0,"the look-up of one hit costs %.2f us" % cost)
	var ranked: Object=world.ai_users.actors[live]
	check(ranked.critical_rate_for_type("melee")==15 and ranked.critical_rate_for_type("ranged")==15 and ranked.critical_rate_for_type("magic")==8 and target.critical_rate_for_type("melee")==8,"the ranked AI user's own band (rank 2: 7%) for its weapon hits on the player")
	monster.queue_free()
	check(world.ai_users.actors[live].pvp_reduction==bases[live]+4 and world.ai_users.actors[other].pvp_reduction==bases[other],"the boundary gives the band to the live actor of its rank only")
	check(state.ranking.held_rank("player")==1 and state.ranking.score("player")==0,"Wednesday 05:00 freezes the ranks")
	check(world._pvp_stat("pvp_damage_reduction")==reduction+5 and world._pve_damage_after_item_buffs(1000,0.0,"melee",true)<hit,"PVP 대미지 리덕션 +5 on an AI user's hit")
	check(world._pve_damage_after_item_buffs(1000,0.0,"melee",false)==monster_hit,"a monster's hit is unchanged")
	check(world._player_critical_rate("melee")==critical,"the character sheet critical is unchanged")
	check(world.death_recovery.free_limit()==free+3,"경험치 일일 무료복구 +3")
	_recover_free()
	var second: String=state.ranking.held.find_key(2)
	check(int(world.ai_users.stats_for(state.member(second)).pvp_reduction)-int(world.ai_users.stats_for(_unranked(state,second)).pvp_reduction)==4,"a ranked AI user carries its own band's reduction")
	var effect: Dictionary=world._combined_active_buffs().get("[PVP북] 랭커 버프 1",{})
	check(effect.get("remaining",0.0)==604800.0 and str(effect.get("desc","")).contains("PVP 무기 크리티컬 확률 10%") and not str(effect.get("desc","")).contains("적용되지 않음"),"the active effect: "+str(effect.get("desc","")))
	var window: Object=hud.original_main_ui_controller.feature_window("pvp_book")
	window._rank_tap("player")
	check(_text(window,BOOK.POPUP+"Nd_Benefit/Label_Buff").contains("PVP 대미지 리덕션 +5") and _text(window,BOOK.POPUP+"Nd_Benefit/Label_Buff").contains("PVP 무기 크리티컬 확률 10%") and not _text(window,BOOK.POPUP+"Nd_Benefit/Label_Buff").contains("적용되지"),"the popup shows the active 랭커 버프: "+_text(window,BOOK.POPUP+"Nd_Benefit/Label_Buff"))
	await _shot("8_popup_buff")
	window.close()
	check(bool(window.last_release.get("released",false)) and not window._help.is_open(),"closing returns the window's cache growth")
	hud.call("_close_workspace")
	hud.open_buff_info()
	await frames()
	var info: Object=hud.original_main_ui_controller.feature_window("buff_info")
	if check(info!=null and info.is_open() and "[PVP북] 랭커 버프 1" in info._shown_keys,"the 버프 정보 window lists the buff: "+str(info._shown_keys if info!=null else [])):
		check(int(info.last_result.filled.icons)==int(info.last_result.filled.rows),"with its original picture")
		await _shot("9_buff_info")
		info.close()
	hud.call("_close_workspace")
	await _shot("10_hud")
	# The same band again: only the effect's time is written, not every stat.
	state.ranking._set_score("player",10)
	state.now_override+=RANK_WEEK
	check(not _stats_published() and state.ranking.held_rank("player")==1 and world._pvp_stat("pvp_damage_reduction")==reduction+5,"the same band in the next week keeps the stats")
	check(world._combined_active_buffs().get("[PVP북] 랭커 버프 1",{}).get("remaining",0.0)==604800.0,"for one more week")
	# A week without scores ends the buff, also on the live actor.
	check(is_instance_valid(world.ai_users.actors.get(live)),"the ranked AI user is still on the field")
	state.now_override+=RANK_WEEK
	check(_stats_published(),"the end of the band publishes the stats")
	check(world.ai_users.actors[live].pvp_reduction==bases[live] and world._pvp_stat("pvp_damage_reduction")==reduction,"the next boundary takes the band away again")
	state.ranking._set_score(live,10)
	state.now_override+=RANK_WEEK
	check(not _stats_published() and world.ai_users.actors[live].pvp_reduction==bases[live]+5,"a week that ranks only others leaves the player's stats")
	world.ai_users.clear_actors()

## Whether the weekly step rebuilt the character state of the HUD.
func _stats_published() -> bool:
	world.hud.character_state["pvp_ranking_test"]=true
	var from: int=Time.get_ticks_usec()
	world.ai_users.tick(1.0)
	var published: bool=not world.hud.character_state.has("pvp_ranking_test")
	print("PVP_RANK_WEEK_US ",Time.get_ticks_usec()-from," published=",published)
	world.hud.character_state.erase("pvp_ranking_test")
	return published

## [chance of a normal hit, criticals of 1000 seeded skill hits].
func _chances(victim: TwilightMonster, kind: String) -> Array:
	var skill: Dictionary={"attack_type":kind,"name":"시험","element":"physical","power":10}
	var count: int=0
	for i: int in range(1000):
		world.rng.seed=i*7919
		if world.original_skills._roll_skill_damage(skill,victim).critical:count+=1
	return [world._normal_hit_damage_roll(victim,kind,{},-1).chance,count]

## A save with 24 AI users grows to 100 on Main; the window lists 100 ranks.
func _hundred() -> void:
	var service: Object=world.ai_users
	var state: Object=service.state
	state.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=9
	state.now_override=WEDNESDAY+7200
	for i: int in range(24):state.create_member(82,rng)
	var old: Dictionary=JSON.parse_string(JSON.stringify(service.export_state()))
	check(not old.has(STATE.RANK_USERS_KEY),"the old save has 24")
	var roster: String=JSON.stringify(state.state.roster)
	var level: int=world.level
	world.level=82
	service.import_state(old)
	check(state.state.roster.size()==24 and state.rank_users.users.size()==76 and JSON.stringify(state.state.roster)==roster,"24 as they were and 76 more")
	var ids: Array=state.state.roster.keys()+state.rank_users.users.keys()
	for round: int in range(3):
		for i: int in range(ids.size()):
			state.now_override+=301
			state.off_field_kill(ids[i],ids[(i+17*(round+1))%ids.size()])
	state.now_override=WEDNESDAY+300*(floori(float(state.now()-WEDNESDAY)/300.0)+2)
	var from: int=Time.get_ticks_usec()
	state.refresh_ranking()
	var sorted: int=Time.get_ticks_usec()-from
	world.hud.open_pvp_book()
	await frames()
	var window: Object=world.hud.original_main_ui_controller.feature_window("pvp_book")
	var a: String=BOOK.A
	if not check(window!=null and window.is_open() and int(window.last_result.filled.ranking.rows)==100,"the window lists 100 ranks: "+str(state.ranking.order.size())):return
	check(int(window.last_result.filled.ranking.mounted)<=12,"only the visible rows are mounted: "+str(window.last_result.filled.ranking.mounted))
	from=Time.get_ticks_usec()
	window._stage()
	var stage_us: int=Time.get_ticks_usec()-from
	var staged: Node=window._scene
	# The ranking users' clans are random; one clan never fights itself.
	var other: Array=ids.filter(func(id: String) -> bool:return id!=ids[1] and not state.same_clan(id,ids[1]))
	check(state.off_field_kill(ids[1],other[-1]),"an off-field fight while the window is open")
	window._tick()
	check(window._scene==staged,"off-field fights between two refreshes do not mount the window again")
	print("PVP_RANKING_100 ",JSON.stringify({"sort_us":sorted,"stage_us":stage_us}))
	# The due refresh of the 100 scores, the first detail and a later one.
	state.now_override+=301
	from=Time.get_ticks_usec()
	window._tick()
	var refresh_us: int=Time.get_ticks_usec()-from
	check(window._scene==staged,"the refresh keeps the mounted window")
	from=Time.get_ticks_usec()
	window._rank_tap(state.ranking.order[2][0])
	var first_us: int=Time.get_ticks_usec()-from
	window._rank_tap("")
	from=Time.get_ticks_usec()
	window._rank_tap(state.ranking.order[3][0])
	print("PVP_RANKING_100_PARTS ",JSON.stringify({"refresh_us":refresh_us,"first_popup_us":first_us,"next_popup_us":Time.get_ticks_usec()-from}))
	check(window._scene==staged and _text(window,BOOK.DETAIL+"Label_Name")==str(window._who(state.ranking.order[3][0]).name),"the next detail is written into the same popup")
	window._rank_tap("")
	await _shot("11_hundred")
	var key: String=window._scrolls.keys().filter(func(name: String) -> bool:return name.contains("Nd_PVPRanking"))[0]
	window._scroll_to(key,window._scrolls[key].min)
	await frames()
	check(window._scrolls[key].mounted.has(99),"the list scrolls to rank 100")
	# A shorter order while scrolled to the end, an empty one, and back.
	var order: Array=state.ranking.order
	for size: int in [40,3,0,100]:
		state.ranking.order=order.slice(0,size)
		check(window._refresh_shown(),"%d ranks are written" % size)
		var view: Dictionary=window._scrolls[key]
		var lines: Array=view.mounted.keys()
		check(lines.all(func(i: int) -> bool:return i<size) and (size==0)==lines.is_empty() and view.value>=view.min and view.value<=0.0 and view.content.position.y==view.value,"%d ranks: rows %s at %.0f" % [size,str(lines),view.value])
		check(_shown(window,a+"Nd_PVPRanking/Nd_Notice")==(size==0),"the notice with %d ranks" % size)
	window._scroll_to(key,window._scrolls[key].min)
	await frames()
	await _shot("12_hundred_end")
	var last: String=state.ranking.order[99][0]
	var newest: String=state.ranking.order.filter(func(entry: Array) -> bool:return str(entry[0]).begins_with("r"))[0][0]
	window._rank_tap(newest)
	check(_shown(window,BOOK.DETAIL+"Nd_Count_User") and _text(window,BOOK.DETAIL+"Label_Name")==str(state.member(newest).name),"the popup of a ranking user")
	await _shot("13_hundred_popup")
	window._rank_tap("")
	window._rank_tap(last)
	check(_text(window,BOOK.DETAIL+"BitmapFontLabel_1")=="100" or _shown(window,BOOK.DETAIL+"BitmapFontLabel_1"),"rank 100 has its number")
	window.close()
	world.hud.call("_close_workspace")
	world.level=level

func _place(id: String) -> Variant:
	for reach: float in [500.0,1500.0,4000.0]:
		var at: Vector2=world.ai_users.field_point(world.player.global_position,100.0,reach)
		if at.is_finite():
			var actor: Variant=world.ai_users.spawn_member(id,at)
			if actor!=null:return actor
	return null

## A third free recovery of the day through the actual recovery and save.
func _recover_free() -> void:
	var service: Object=world.death_recovery
	var id: String=str(int(service.state.next_id))
	service.state.next_id=int(id)+1
	service.state.last_time=service.now()
	service.state.free_day=service._day(service.now())
	service.state.free_used=2
	service.state.records.append({"id":id,"at":service.now(),"level":35,"exp":100,"cost":100,"map":"","cause":"","exp_claimed":false,"item_claimed":true,"revived":true,"item":{}})
	var done: Dictionary=service.recover(service.quote(id,"exp","free"))
	check(done.get("ok",false) and int(service.state.free_used)==2 and int(service.state.free_bonus_used)==1 and service.free_remaining()==2,"the ranker's extra free recovery is used and counted: "+str(done))
	check(service.validate(service.export_state()).is_empty(),"its save passes the check")

const RANK_WEEK=604800
func _unranked(state: Object, id: String) -> Dictionary:
	var copy: Dictionary=state.member(id).duplicate()
	copy.id="nobody"
	return copy

## Main starts on a save file with 24 AI users: its save is read before the AI
## service is configured, and the 76 new ones still get the player's levels.
func _boot_old_save() -> void:
	var service: Object=world.ai_users
	var state: Object=service.state
	state.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=11
	for i: int in range(24):state.create_member(82,rng)
	world.level=82
	var roster: Dictionary=JSON.parse_string(JSON.stringify(state.state.roster))
	var path: String=world.save_path()
	_save_file=path
	if FileAccess.file_exists(path):_save_before=FileAccess.get_file_as_bytes(path)
	check(world._save_game_durable(true)==OK,"the old save is written")
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(int(saved.level)==82 and saved.ai_users.roster.size()==24 and not saved.ai_users.has(STATE.RANK_USERS_KEY),"it has level 82 and 24 AI users only")
	service=null
	state=null
	world.queue_free()
	world=null
	await frames(8)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	var users: Dictionary=world.ai_users.state.rank_users.users
	var levels: Array=users.values().map(func(entry: Dictionary) -> int:return int(entry.level))
	check(world.level==82 and users.size()==76 and levels.min()>=76 and levels.max()<=88,"76 new ones around level 82 after a real start: "+str([world.level,users.size(),levels.min(),levels.max()]))
	var now: Dictionary=JSON.parse_string(JSON.stringify(world.ai_users.state.state.roster))
	var same: bool=now.size()==24
	for id: String in roster:
		for key: String in ["name","class_id","level","clan","personality"]:same=same and now.has(id) and now[id][key]==roster[id][key]
	check(same,"the 24 of the save are as they were")

func _run() -> void:
	if not PRESENCE.definitions():
		var state=STATE.new()
		var rng:=RandomNumberGenerator.new()
		var who: Dictionary=state.create_member(60,rng)
		check(SOURCE.tables().is_empty() and _fight(state,"player",str(who.id)).gains.is_empty() and state.pvp_records().size()==1 and not state.export_state().has(STATE.RANKING_KEY),"without the original rows nothing is ranked or saved")
		print("PVP_RANKING_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},false,"PVP 랭킹 on actual Main")))
		quit(0 if failures.is_empty() else 1)
		return
	root.size=Vector2i(2000,897)
	_tables()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.ai_users.clear_actors()
	var state: Object=world.ai_users.state
	state.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	for i: int in range(24):state.create_member(60,rng)
	state.now_override=WEDNESDAY+3600
	# The test's fights only: no field users and no off-field step.
	world.ui_preferences[world.ai_users.SETTING_ENABLED]=false
	if check(world.hud.original_main_ui_controller!=null,"the original UI is mounted"):
		await _window(state)
		if failures.is_empty():await _buff(state)
		if failures.is_empty():await _hundred()
		if failures.is_empty():await _boot_old_save()
	state=null
	if world!=null:world.queue_free()
	world=null
	await frames()
	if not _save_file.is_empty():
		if _save_before.is_empty():DirAccess.remove_absolute(_save_file)
		else:FileAccess.open(_save_file,FileAccess.WRITE).store_buffer(_save_before)
	print("PVP_RANKING_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
