extends SceneTree
## 랭킹 on actual Main with the original 523 pack (without it: only that nobody
## is ranked). The benefit table equals the original RankBonusSetView / Bonus /
## RankBuffClass rows and the bound texts the original text rows. By real
## touches: the menu cell, the notice before the first refresh, the daily
## refresh while the window is open, the list to rank 100, the own row, the
## class picker, the slot help and the back key. The bonuses reach the
## character, the AI users and the 버프 정보 window and go away again; the save,
## a restart, an old and a damaged save, a class change, and the window without
## its scenes. Prints what the parts cost.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const SOURCE=preload("res://scripts/ai_users/exp_rank_source523.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_ranking_window.gd")
const CLASSES=preload("res://scripts/characters/class_catalog.gd")
## Thursday 2026-12-24 05:01 KST.
const TURN=1798056060
const DAY=86400
var checks: int=0
var failures: Array[String]=[]
var world: Node
var _save_file: String=""
var _save_before: PackedByteArray=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("EXP_RANKING_MAIN_FAIL: ",label)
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

func _back() -> void:
	for pressed: bool in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.physical_keycode=KEY_ESCAPE
		key.pressed=pressed
		root.push_input(key,true)
		await process_frame
	await frames()

func _node(window: Object, scene: Node2D, out: Dictionary, path: String) -> Node2D:
	var located: Dictionary=window._locate(scene,out,path)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func _tap(window: Object, scene: Node2D, out: Dictionary, path: String) -> void:
	var node: Node2D=_node(window,scene,out,path)
	if not check(node!=null and node.has_meta("source_button"),"a button at "+path):return
	var area: Control=node.get_meta("source_button")._input_area
	await _tap_at(area.get_global_transform_with_canvas()*(area.size*0.5))

func _said(window: Object, scene: Node2D, out: Dictionary, path: String) -> String:
	var node: Node2D=_node(window,scene,out,path)
	return "\n".join(node.get_meta("source_text").source_lines) if node!=null and node.has_meta("source_text") else ""

func _shown(window: Object, scene: Node2D, out: Dictionary, path: String) -> bool:
	var node: Node2D=_node(window,scene,out,path)
	return node!=null and node.is_visible_in_tree()

func _shot(name: String) -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--capture-dir="):
			await frames(12)
			await RenderingServer.frame_post_draw
			var picture: Image=root.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.save_png(value.trim_prefix("--capture-dir=").path_join(name+".png"))

func _desc(id: int) -> String:
	var found: Array=ROWS.related("DescData_Korean","ID",id)
	return str(found[-1].Description).strip_edges() if not found.is_empty() else ""

func _tables() -> void:
	var source: Dictionary=SOURCE.tables()
	if not check(source.get("count")==100 and source.server.size()==16 and source.classes.size()==13 and source.buffs.size()==4,"the original tables: "+str(source.keys())):return
	var held: Dictionary={}
	for view: Dictionary in source.server:held[view.id]=view
	for id: int in source.classes:
		for view: Dictionary in source.classes[id]:held[view.id]=view
	var apply: Dictionary={}
	for row: Dictionary in ROWS.rows("RankBuffBonusSet"):apply[int(row.ID)]=row
	var bonuses: Dictionary={}
	for row: Dictionary in ROWS.rows("RankBonusSetBonus"):bonuses[int(row.RankBonusSetID)]=bonuses.get(int(row.RankBonusSetID),[])+[ROWS.row("Bonus",int(row.BonusID))]
	var home: int=0
	for row: Dictionary in ROWS.rows("RankBonusSetView"):
		if int(row.RankLeaderBoardTypeID) in [162,182]:continue
		home+=1
		var view: Dictionary=held.get(int(row.ID),{})
		var values: Array=bonuses[int(row.RankBonusSetID)].map(func(bonus: Dictionary) -> int:return int(bonus.Value))
		check([view.get("max"),view.get("class_id"),view.get("on"),view.get("off"),view.get("name")]==[int(row.MaxEffectiveRank),int(row.ClassID),int(row.OnIconAssetID),int(row.OffIconAssetID),_desc(int(row.DescID))]
			and SOURCE.SLOTS[view.slot]==str(ROWS.row("RankBonusSetSlot",int(row.RankBonusSetSlotID)).Name) and view.lines.size()==values.size(),"view row %d: %s" % [int(row.ID),str(view)])
		var set_row: Dictionary=apply.get(int(row.ID),{})
		check([set_row.get("RankLeaderBoardTypeID"),set_row.get("MaxEffectiveRank"),set_row.get("RankBonusSetID")]==[row.RankLeaderBoardTypeID,row.MaxEffectiveRank,row.RankBonusSetID],"the applied set is the shown one: %d" % int(row.ID))
		check(view.values.values().reduce(func(a: int, b: int) -> int:return a+b,0)==values.reduce(func(a: int, b: int) -> int:return a+b,0)-view.unapplied.size(),"every value but the unapplied ones: "+str(view.values))
	check(held.size()==home and home==42,"every home view once: %d %d" % [held.size(),home])
	var texts: Array=[]
	for id: int in [34,24,14,4]:texts.append_array(held[id].lines)
	check(texts==["STR +1","PVP 대미지 리덕션 +2","무게 50% 이상일 때 HP/MP 자연 회복","PVP 근거리 추가 대미지 +2","PVP 원거리 추가 대미지 +2","PVP 마법 추가 대미지 +2","무게 82% 이상일 때 공격 가능","Max HP +100"],"the original names, signs and units: "+str(texts))
	check(held.values().all(func(view: Dictionary)->bool:return view.unapplied.is_empty()) and held[4].values=={"attack_over_weight":1,"hp_flat":100},"every row has a receiver, the 82% one too: "+str(held[4].values))
	check(source.buffs.map(func(buff: Dictionary) -> Array:return [buff.max,buff.id,buff.name])==[[10,288,"랭크 4단계"],[30,285,"랭크 3단계"],[60,282,"랭크 2단계"],[100,279,"랭크 1단계"]] and [source.class_buff.id,source.class_buff.name]==[52684,"클래스 랭크"],"RankBuffClass")
	check(STATE.rule("exp_ranking","refresh_hour",0)==int(ROWS.row("ConstantData",52253).Value) and STATE.rule("exp_ranking","refresh_minute",0)==int(ROWS.row("ConstantData",52263).Value),"05:01")
	var fixed: Dictionary={}
	for row: Dictionary in ROWS.rows("UIStaticTextData_Korean"):fixed[str(row.TextDesc)]=str(row.Text)
	check(fixed.get("RANKING_ALL\\LABEL_NOTICE_1")==WINDOW.LEFT_TEXT % [0,0,0] and str(ROWS.row("UITextData_Korean",31984).Description)==WINDOW.EVERY_CLASS,"the original texts")

## The 24 at levels 90 to 67, the 76 below them; classes in turn, no clan.
func _people(state: Object) -> void:
	state.reset()
	state.now_override=TURN-3600
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	var names: Array=["knight","elf","wizard","darkelf","prince"]
	for i: int in range(24):state.create_member(60,rng).merge({"level":90-i,"exp":0,"class_id":names[i%5],"clan":"crimson" if i==0 else ""},true)
	state.player_level=60
	state.rank_users.ensure(state)
	var n: int=0
	for who: Dictionary in state.rank_users.users.values():
		n+=1
		who.merge({"level":60-n/4,"class_id":names[n%5],"clan":""},true)
	# The day before the first refresh is seen, however few frames have passed.
	state.tick(1.0)

func _row(window: Object, i: int) -> Array:
	var scene: Node2D=window._scrolls[window._list_key].mounted[i]
	return [scene,scene.get_meta("ranking_row").out]

func _check_rows(window: Object, label: String) -> void:
	var ranking: Object=world.ai_users.state.exp_ranking
	var ids: Array=ranking.board(window.class_id)
	var view: Dictionary=window._scrolls[window._list_key]
	var good: bool=not view.mounted.is_empty()
	var wrong: String=""
	var seen: Dictionary={}
	for i: int in view.mounted:
		var row: Array=_row(window,i)
		var id: String=ids[i]
		var part: String="Panel/Nd_MyInfo" if id=="player" else "Panel/Nd_Normal"
		var rank: int=ranking.rank(id,window.class_id>0)
		var ok: bool=_said(window,row[0],row[1],part+"/Label_Name")==window._who(id).name and (rank<=3)==_shown(window,row[0],row[1],"Panel/Img_Rank_0%d" % mini(rank,3))
		ok=ok and (rank<=3 or _said(window,row[0],row[1],part+"/Label_Ranking")==str(rank)) and seen.get(row[0].position.y)==null
		ok=ok and is_equal_approx(row[0].position.y,window._row_y(view,i)) and not _shown(window,row[0],row[1],"Panel/Nd_Normal" if id=="player" else "Panel/Nd_MyInfo")
		var slots: Array=ranking.slots(id,window.class_id>0)
		for n: int in range(4):ok=ok and _shown(window,row[0],row[1],"Panel/Btn_Slot_%d/Image" % (n+1))==not slots[n].is_empty()
		seen[row[0].position.y]=true
		var stem: String=str(WINDOW.CLASS_FILTER.BUTTON_CLASS.find_key(ranking.class_of(id)))
		var frame: Texture2D=window._pack.texture({"path":"Icn_%s_Off%s.png" % [stem,"" if id=="player" else "_Gray"],"plistFile":"UI_Resource/Atlas_Icon.plist","resourceType":1},true)
		ok=ok and frame!=null and _node(window,row[0],row[1],part+"/Img_Class").get_meta("source_image").texture==frame
		if not ok:wrong+=" %d:%s" % [i,id]
		good=good and ok
	check(good,label+": the mounted rows show their users"+wrong)

## The lines beside 클래스 선택 mirror each other about its middle, each with its
## diamond on the inner end, and neither reaches into the text.
func _check_title(window: Object) -> void:
	var base: String=WINDOW.TITLE_DECO_L.trim_suffix("1")
	var spans: Array=[]
	for side: String in ["1","2"]:
		var line: Node2D=_node(window,window._scene,window._out,base+side)
		var mark: Node2D=_node(window,window._scene,window._out,base+side+"/Image")
		if not check(line!=null and mark!=null,"the title line "+side):return
		var picture: Control=line.get_meta("source_image")
		var into: Transform2D=(line.get_parent() as Node2D).get_global_transform().affine_inverse()
		var box: Rect2=(into*picture.get_global_transform())*Rect2(Vector2.ZERO,picture.size)
		# The outer end of the picture is its faded one: its own right edge.
		var tail: Vector2=(into*picture.get_global_transform())*Vector2(picture.size.x,0)
		spans.append([roundi(box.position.x),roundi(box.end.x),roundi(tail.x),roundi((into*mark.global_position).x)])
	check(spans==[[-118,-38,-118,-32],[89,169,169,83]],"the gold lines run away from the title: "+str(spans))

func _window(state: Object) -> void:
	var hud: Node=world.hud
	var ranking: Object=state.exp_ranking
	hud.toggle_menu()
	await frames(8)
	var tile: Control=hud.workspace.find_child("MenuTile_ranking",true,false)
	if not check(tile!=null and tile.get_index()==13 and hud.original_main_ui_status.get("menu_tile_ranking",{}).get("ok",false),"the original menu cell row 3 column 4: "+str(hud.original_main_ui_status.get("menu_tile_ranking"))):return
	await _shot("0_menu")
	var from: int=Time.get_ticks_usec()
	await _tap_at(tile.get_global_transform_with_canvas()*(tile.size*0.5))
	var window: Object=hud.original_main_ui_controller.feature_window("ranking")
	if not check(window!=null and window.is_open() and hud.active_section=="ranking","a touch on it opens the window: "+str(hud.original_main_ui_status.get("ranking_window")).left(300)):return
	print("EXP_RANKING_FIRST_OPEN_US ",Time.get_ticks_usec()-from," (with 6 frames)")
	check(_shown(window,window._scene,window._out,WINDOW.NOTICE+"Label_Notice") and _said(window,window._scene,window._out,WINDOW.NOTICE+"Label_Notice")=="랭킹 초기화 이후 랭킹정보가 출력됩니다.","before the first refresh: the original notice: "+_said(window,window._scene,window._out,WINDOW.NOTICE+"Label_Notice"))
	check(_said(window,window._scene,window._out,WINDOW.A+"Label_Notice_1")=="남은시간 : 00일 01시간 00분" and window._classes.size()==14 and int(window.last_result.filled.rows)==0,"an hour left, fourteen class buttons, no row")
	check(not window._out.keys().any(func(key: String) -> bool:return key.contains("Btn_World") or key.contains("Btn_Master")),"no 월드 and no 마스터 tab")
	await _shot("1_empty")
	# The daily refresh while it is open.
	var staged: Node=window._scene
	state.now_override=TURN
	world.level=82
	world.experience=world.exp_need/2
	world.ai_users.tick(1.0)
	window._tick()
	await frames()
	check(window._scene==staged and ranking.order.size()==100 and int(window.last_result.filled.rows)==100 and not _shown(window,staged,window._out,WINDOW.NOTICE+"Label_Notice"),"the refresh is written into the open window: "+str([window._scene==staged,window.is_open(),ranking.order.size(),window.last_result.get("filled"),window._dragging,window._shown,window._mark()]))
	check(_said(window,staged,window._out,WINDOW.A+"Label_Notice_1")=="남은시간 : 01일 00시간 00분","a day to the next one: "+_said(window,staged,window._out,WINDOW.A+"Label_Notice_1"))
	check(ranking.rank("player")==9 and int(window._scrolls[window._list_key].mounted.size())<=11,"the player is ninth, only the rows in view are mounted: %d %d" % [ranking.rank("player"),window._scrolls[window._list_key].mounted.size()])
	_check_rows(window,"after the first refresh")
	var row: Array=_row(window,1)
	check(_shown(window,row[0],row[1],"Panel/Icon_New") and not _shown(window,row[0],row[1],"Panel/Icon_Keep"),"everybody is new the first time")
	# Ninth on the server and third of his class: each log line has its own rank.
	var said: Array=world.ai_users.events.filter(func(event: Dictionary) -> bool:return event.kind=="exp_rank").map(func(event: Dictionary) -> String:return event.text)
	check(ranking.rank("player",true)==3 and said==["랭크 4단계 적용 · 랭킹 9위","클래스 랭크 적용 · 랭킹 3위"],"the log names the rank of each buff: "+str(said))
	_check_title(window)
	await _shot("2_server")
	# The own row, scrolled into view.
	var middle:=Vector2(800,560)
	await _drag(middle,Vector2(0,-160))
	_check_rows(window,"after a drag")
	var own: Array=_row(window,8)
	check(_shown(window,own[0],own[1],"Panel/Nd_MyInfo") and _said(window,own[0],own[1],"Panel/Nd_MyInfo/Label_Name")==world.character_display_name,"the own row is marked")
	await _shot("3_own_row")
	# A row has no menu; a slot opens its text.
	var behind: Dictionary=window._help
	var name_node: Node2D=_node(window,own[0],own[1],"Panel/Nd_MyInfo/Label_Name")
	await _tap_at(name_node.get_global_transform_with_canvas().origin)
	check(window._help==behind and window.is_open(),"a touched row opens nothing")
	await _tap(window,own[0],own[1],"Panel/Btn_Slot_4")
	if check(window.probability_scene()!=null,"a touched slot opens its text"):
		check(_said(window,window._help.scene,window._help.out,"Nd_Help/Text_Title")=="랭크 4단계" and _said(window,window._help.scene,window._help.out,"Nd_Help/Text_Line_1")=="무게 82% 이상일 때 공격 가능\nMax HP +100","the original text of rank 4: "+_said(window,window._help.scene,window._help.out,"Nd_Help/Text_Line_1"))
		await _shot("4_slot_help")
		var held: float=window._scrolls[window._list_key].value
		await _tap(window,window._classes[1].scene,window._classes[1].out,"Panel/Btn_Off")
		check(window.class_id==0 and window.probability_scene()==null and window.is_open(),"a touch behind it only closes the text")
		await _tap(window,own[0],own[1],"Panel/Btn_Slot_3")
		await _drag(middle,Vector2(0,-200))
		check(window._scrolls[window._list_key].value==held and window.probability_scene()==null,"and a drag does not move the list")
		await _tap(window,own[0],own[1],"Panel/Btn_Slot_3")
		await _tap(window,window._scene,window._out,WINDOW.A+"Nd_TopMenu/Btn_Close")
		check(window.is_open() and window.probability_scene()==null,"nor the 닫기 behind it")
		await _tap(window,own[0],own[1],"Panel/Btn_Slot_2")
		check(window.probability_scene()!=null and _said(window,window._help.scene,window._help.out,"Nd_Help/Text_Line_1")=="PVP 대미지 리덕션 +2","the second slot")
		await _back()
		check(window.is_open() and window.probability_scene()==null,"the back key closes the text first")
	# To rank 100: the same row scenes, written again.
	var built: int=window.built_rows
	for i: int in range(60):
		if window._scrolls[window._list_key].value<=window._scrolls[window._list_key].min:break
		await _drag(middle,Vector2(0,-420))
	check(window._scrolls[window._list_key].mounted.has(99) and window.built_rows-built<=2,"the list scrolls to rank 100 with its rows: %d built" % (window.built_rows-built))
	_check_rows(window,"at the end")
	var last: Array=_row(window,99)
	await _shot("5_rank_100")
	await _tap(window,last[0],last[1],"Panel/Btn_Slot_1")
	check(window.probability_scene()!=null and _said(window,window._help.scene,window._help.out,"Nd_Help/Text_Title")=="랭크 1단계","the first slot of rank 100")
	await _back()
	# The class picker.
	await _tap(window,window._classes[1].scene,window._classes[1].out,"Panel/Btn_Off")
	var knights: Array=ranking.board(1)
	check(window.class_id==1 and window._scene==staged and int(window.last_result.filled.rows)==knights.size() and window._scrolls[window._list_key].value==0.0 and knights.has("player"),"the knight board from its top: %d" % knights.size())
	_check_rows(window,"the knight board")
	row=_row(window,0)
	check(not _shown(window,row[0],row[1],"Panel/Btn_Slot_3") and _shown(window,row[0],row[1],"Panel/Btn_Slot_2") and _shown(window,window._classes[1].scene,window._classes[1].out,"Panel/Btn_On") and not _shown(window,window._classes[0].scene,window._classes[0].out,"Panel/Btn_On"),"two benefits on a class board, one lit button")
	await _tap(window,row[0],row[1],"Panel/Btn_Slot_1")
	check(window.probability_scene()!=null and _said(window,window._help.scene,window._help.out,"Nd_Help/Text_Title")=="클래스 랭크 1단계","its text")
	await _back()
	await _shot("6_class_knight")
	var picker: Vector2=window._classes[3].scene.get_global_transform_with_canvas().origin
	await _drag(picker,Vector2(0,-150))
	await _drag(picker,Vector2(0,-700))
	await _tap(window,window._classes[142].scene,window._classes[142].out,"Panel/Btn_Off")
	check(window.class_id==142 and int(window.last_result.filled.rows)==0 and window._scrolls[window._list_key].mounted.is_empty() and window.is_open(),"a class nobody plays has an empty board")
	await _shot("7_class_empty")
	await _drag(picker,Vector2(0,900))
	await _tap(window,window._classes[0].scene,window._classes[0].out,"Panel/Btn_Off")
	check(window.class_id==0 and int(window.last_result.filled.rows)==100,"and back to 클래스 전체")
	_check_rows(window,"클래스 전체 again")
	# A name the original font cannot write, in and out of the same rows.
	var own_name: String=world.character_display_name
	world.character_display_name="漢龍é"
	window._tick()
	check(window._scene==staged,"a renamed player is written into the open window")
	_check_rows(window,"with a rare name")
	world.character_display_name=own_name
	window._tick()
	_check_rows(window,"with the plain name again")
	# The next day: marks, the same scene.
	world.level=87
	state.now_override+=DAY
	world.ai_users.tick(1.0)
	from=Time.get_ticks_usec()
	window._tick()
	var refresh_us: int=Time.get_ticks_usec()-from
	await frames()
	check(window._scene==staged and ranking.rank("player")==4,"the second day: %d" % ranking.rank("player"))
	_check_rows(window,"the second day")
	var rise: Array=_row(window,3)
	var drop: Array=_row(window,4)
	var keep: Array=_row(window,0)
	check(_shown(window,rise[0],rise[1],"Panel/Icon_Rise") and _shown(window,drop[0],drop[1],"Panel/Icon_Drop") and _shown(window,keep[0],keep[1],"Panel/Icon_Keep") and not _shown(window,rise[0],rise[1],"Panel/Icon_New"),"상승, 하락 and 유지")
	await _shot("8_second_day")
	# What it costs.
	var class_us: Array=[]
	for id: int in [1,2,3,0]:
		from=Time.get_ticks_usec()
		window._choose_class(id)
		class_us.append(Time.get_ticks_usec()-from)
	var scroll_us: Array=[]
	for i: int in range(60):
		from=Time.get_ticks_usec()
		window._scroll_to(window._list_key,-59.0*float(i))
		scroll_us.append(Time.get_ticks_usec()-from)
	scroll_us.sort()
	from=Time.get_ticks_usec()
	for i: int in range(100):window._tick()
	var tick_us: float=(Time.get_ticks_usec()-from)/100.0
	from=Time.get_ticks_usec()
	window._stage()
	var stage_us: int=Time.get_ticks_usec()-from
	await _back()
	check(not window.is_open() and hud.active_section!="ranking" and bool(window.last_release.get("released",false)),"the back key closes the window: "+str(hud.active_section))
	from=Time.get_ticks_usec()
	hud.open_ranking()
	print("EXP_RANKING_WINDOW_COST ",JSON.stringify({"open_us":Time.get_ticks_usec()-from,"build_us":stage_us,"daily_write_us":refresh_us,"class_us":class_us,"scroll_line_median_us":scroll_us[30],"scroll_line_worst_us":scroll_us[59],"tick_us":tick_us}))
	await frames()
	await _tap(window,window._scene,window._out,WINDOW.A+"Nd_TopMenu/Btn_Close")
	check(not window.is_open(),"닫기 closes it")

## Whether the daily step published the character's stats.
func _day_passes(level: int) -> bool:
	world.level=level
	world.ai_users.state.now_override+=DAY
	world.hud.character_state["exp_ranking_test"]=true
	var from: int=Time.get_ticks_usec()
	world.ai_users.tick(1.0)
	var published: bool=not world.hud.character_state.has("exp_ranking_test")
	print("EXP_RANK_DAY_US ",Time.get_ticks_usec()-from," published=",published)
	world.hud.character_state.erase("exp_ranking_test")
	return published

func _numbers() -> Dictionary:
	return {"free":world.hud.character_state.get("attack_over_weight"),"str":world._effective_attribute("STR"),"hp":world._effective_max_hp(),"reduction":int(world._pvp_stat("pvp_damage_reduction")),
		"melee":world._pvp_outgoing_bonus("melee"),"ranged":world._pvp_outgoing_bonus("ranged"),"magic":world._pvp_outgoing_bonus("magic"),"monster":world._pve_damage_after_item_buffs(1000,0.0,"melee",false)}

## [attack, skill] refused with nine tenths of the published capacity carried.
func _over_weight() -> Array:
	var sheet: Dictionary=world.hud.character_state
	var carried: Variant=sheet.carried_points
	sheet.carried_points=float(sheet.carrying_capacity)*0.9
	var out: Array=[world.over_attack_weight(),not world.skill_weight_refusal({}).is_empty()]
	sheet.carried_points=carried
	return out

func _bonuses(state: Object) -> void:
	var ranking: Object=state.exp_ranking
	# Level 99 twice, so that only the rank differs from the plain numbers.
	_day_passes(40)
	check(ranking.rank("player")==0,"level 40 is outside the hundred")
	world.level=99
	var plain: Dictionary=_numbers()
	check(plain.free==false and _over_weight()==[true,true],"without the bonus more than 82% of the weight refuses attacks and skills")
	var live: String=ranking.board()[0]
	var other: String=state.state.roster.keys()[23]
	world.ai_users._populate_pending=false
	world.ai_users._populated=true
	for id: String in [live,other]:
		if not check(_place(id)!=null,"an AI user on the field: "+id):return
		world.ai_users.actors[id].process_mode=Node.PROCESS_MODE_DISABLED
	var kind: String=str(STATE.class_record(state.member(live).class_id).attack_type)
	check(world.ai_users.actors[live].pvp_reduction-_plain(state,live).pvp_reduction==4 and world.ai_users.actors[live].pvp_damage-_plain(state,live).pvp_damage==2,"rank 1 and class rank 1 of an AI user: PVP values of its own (%s)" % kind)
	check(_day_passes(99) and ranking.rank("player")==1 and ranking.rank("player",true)==1,"a new rank publishes the stats")
	var ranked: Dictionary=_numbers()
	check(ranked.str==plain.str+2 and ranked.hp>=plain.hp+100 and ranked.reduction==plain.reduction+4,"STR +1 twice, Max HP +100, PVP 대미지 리덕션 +2 twice: %s -> %s" % [str(plain),str(ranked)])
	check(ranked.melee==plain.melee+2 and ranked.ranged==plain.ranged+2 and ranked.magic==plain.magic+2 and ranked.monster==plain.monster,"PVP 추가 대미지 +2 of each kind, nothing against monsters")
	check(world.ai_users.state.ranking.buff_value("player","hpmp_regen_over_weight")==1,"half the weight no longer stops the recovery (exp_ranking_test has the rules)")
	check(ranked.free==true and _over_weight()==[false,false],"rank 10 attacks and casts above 82% of the weight, from the publish of the refresh")
	var info_rows: Dictionary=world.hud.passive_buff_rows()
	check(info_rows.has("exp_rank_288") and info_rows.has("exp_rank_52684") and not info_rows.has("exp_rank_279"),"the effect row holds 랭크 4단계 and 클래스 랭크")
	world.hud.open_buff_info("exp_rank_288")
	await frames()
	var info: Object=world.hud.original_main_ui_controller.feature_window("buff_info")
	if check(info!=null and info.is_open() and "exp_rank_288" in info._shown_keys and "exp_rank_52684" in info._shown_keys and int(info.last_result.filled.icons)==int(info.last_result.filled.rows),"the 버프 정보 window lists them with their pictures: "+str(info.last_result.get("filled") if info!=null else null)):
		var text: String=info._effect_description(info_rows.exp_rank_288)
		check(text.contains("STR +1") and text.contains("Max HP +100") and text.contains("무게 82% 이상일 때 공격 가능") and not text.contains("적용되지 않음") and text.contains("랭킹 1~10위에게 제공되는 혜택"),"their lines and the original text: "+text)
		await _shot("9_buff_info")
		info.close()
	world.hud.call("_close_workspace")
	await _shot("10_hud")
	check(not _day_passes(99) and _numbers()==ranked,"the same rank the next day publishes nothing")
	# Days away, and the clock.
	world.hp=world._effective_max_hp()
	state.now_override+=DAY*6
	var version: int=ranking.version
	check(_day_passes(40) and ranking.version==version+1 and ranking.rank("player")==0,"seven days away: one refresh takes the ranks away")
	check(world.hp<=world._effective_max_hp(),"HP is not above the smaller Max HP")
	world.level=99
	check(_numbers()==plain and not world.hud.passive_buff_rows().has("exp_rank_288"),"every bonus is gone again: %s" % str(_numbers()))
	check(_over_weight()==[true,true],"and the weight refuses attacks and skills again")
	state.now_override-=DAY*3
	world.ai_users.tick(1.0)
	check(ranking.version==version+1 and ranking.rank("player")==0,"a clock set back refreshes nothing")
	_day_passes(99)
	check(ranking.rank("player")==1,"and the next 05:01 refreshes")
	# Another class: the ranking stands until the next refresh.
	var job: String=world.job_class
	world.job_class="요정"
	check(ranking.class_of("player")==1 and ranking.buff_value("player","strFlat")==2,"a class change waits for the refresh")
	_day_passes(99)
	check(ranking.class_of("player")==2 and ranking.buff_value("player","strFlat")==0 and ranking.buff_value("player","dexFlat")==2 and ranking.board(2)[0]=="player" and not ranking.board(1).has("player"),"then his new class counts")
	world.job_class=job
	_day_passes(99)
	world.ai_users.clear_actors()

func _plain(state: Object, id: String) -> Dictionary:
	var copy: Dictionary=state.member(id).duplicate()
	copy.id="nobody"
	return world.ai_users.stats_for(copy)

func _place(id: String) -> Variant:
	for reach: float in [500.0,1500.0,4000.0]:
		var at: Vector2=world.ai_users.field_point(world.player.global_position,100.0,reach)
		if at.is_finite():
			var actor: Variant=world.ai_users.spawn_member(id,at)
			if actor!=null:return actor
	return null

## Main starts again on its save, then on an old and on a damaged one.
func _boots(state: Object) -> void:
	var path: String=world.save_path()
	_save_file=path
	if FileAccess.file_exists(path):_save_before=FileAccess.get_file_as_bytes(path)
	var order: Array=JSON.parse_string(JSON.stringify(state.exp_ranking.order))
	var from: int=Time.get_ticks_usec()
	for i: int in range(20):world.ai_users.export_state()
	print("EXP_RANKING_EXPORT_US ",(Time.get_ticks_usec()-from)/20.0)
	world.hp=world._effective_max_hp()
	var hp: int=world.hp
	check(world._save_game_durable(true)==OK,"the save is written")
	var text: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(text.ai_users.exp_rank.rows.size()==100 and int(text.ai_users.exp_rank.v)==1,"with the ranking")
	# The real clock of the new start is not the test's: the same day, so that
	# nothing is due.
	var day: int=state.exp_ranking.day_of(int(Time.get_unix_time_from_system()))
	state=null
	for kind: String in ["same","old","damaged"]:
		var data: Dictionary=text.duplicate(true)
		data.ai_users.exp_rank.day=day
		if kind=="old":data.ai_users.erase("exp_rank")
		elif kind=="damaged":data.ai_users.exp_rank.rows="?"
		world.queue_free()
		world=null
		await frames(8)
		FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data))
		world=load("res://Main.tscn").instantiate()
		root.add_child(world)
		await QA.wait_for_aden_source(self,world)
		world.save_timer=-100000
		var now: Object=world.ai_users.state.exp_ranking
		check(world.level==99 and world.ai_users.state.state.roster.size()==24,"the %s save opens" % kind)
		if kind=="same":
			check(JSON.parse_string(JSON.stringify(now.order))==order and now.rank("player")==1 and world.hud.passive_buff_rows().has("exp_rank_288") and _over_weight()==[false,false] and world.hp==hp,"the ranks, the bonuses and the full HP are back: %d %d" % [world.hp,hp])
		else:check(now.board().is_empty() and now.buff_value("player","hp_flat")==0,"without a ranking until the next refresh")

func _without_scenes() -> void:
	var controller: Object=world.hud.original_main_ui_controller
	for key: String in ["TWILIGHT_SOURCE523_UI_ICONS","TWILIGHT_SOURCE523_UI_ICONS_SHA256"]:OS.set_environment(key,"")
	var kept: Variant=controller._feature_windows.get("ranking")
	controller._feature_windows.erase("ranking")
	world.hud.open_ranking()
	await frames()
	check(not controller.feature_window_is_open("ranking") and world.hud.active_section=="ranking" and world.hud.workspace.visible,"without the original scenes the menu cell only says so: "+str(world.hud.original_main_ui_status.get("ranking_window")))
	await _shot("11_unavailable")
	world.hud.call("_close_workspace")
	if kept!=null:controller._feature_windows["ranking"]=kept

func _run() -> void:
	if not PRESENCE.definitions():
		var state=STATE.new()
		var rng:=RandomNumberGenerator.new()
		state.now_override=TURN-10
		state.create_member(60,rng)
		state.rank_users.ensure(state)
		state.tick(1.0)
		state.now_override=TURN+10
		state.tick(1.0)
		check(SOURCE.tables().is_empty() and not state.exp_ranking_due and state.exp_ranking.order.is_empty() and not state.export_state().has(STATE.EXP_RANKING_KEY),"without the original rows nobody is ranked and nothing is saved")
		print("EXP_RANKING_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},false,"랭킹 on actual Main")))
		quit(0 if failures.is_empty() else 1)
		return
	root.size=Vector2i(2000,897)
	# The blends the phone draws: without the desktop's screen copies, which
	# leave text after a clipped-out copy as blocks on a software renderer.
	if Array(OS.get_cmdline_user_args()).any(func(value: String) -> bool:return value.begins_with("--capture-dir=")):preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available=false
	_tables()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.ui_preferences[world.ai_users.SETTING_ENABLED]=false
	world.ai_users.clear_actors()
	var state: Object=world.ai_users.state
	_people(state)
	check(world.job_class=="기사","the test character is a knight: "+str(world.job_class))
	if check(world.hud.original_main_ui_controller!=null,"the original UI is mounted"):
		await _window(state)
		if failures.is_empty():await _bonuses(state)
		if failures.is_empty():await _boots(state)
		if failures.is_empty():await _without_scenes()
	state=null
	if world!=null:world.queue_free()
	world=null
	await frames()
	if not _save_file.is_empty():
		if _save_before.is_empty():DirAccess.remove_absolute(_save_file)
		else:FileAccess.open(_save_file,FileAccess.WRITE).store_buffer(_save_before)
	print("EXP_RANKING_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
